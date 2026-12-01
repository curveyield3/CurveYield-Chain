#!/usr/bin/env python3
"""Rolling mainnet deployment using the proven two-node handoff.

Uses the existing testnet handoff transport/checkpoint/receipt helpers.
No testnet credentials, test transaction driver, or disposable parent.
Actual execution is explicitly dispatched after deployment; never on push.
"""
import atexit, copy, datetime, hashlib, importlib.util, json, os, pathlib, re, shutil, subprocess, sys, time
import yaml
from eth_account import Account
from eth_abi import decode, encode
from eth_utils import keccak, to_checksum_address

HERE=pathlib.Path(__file__).resolve().parent
def load_module(name,path):
    spec=importlib.util.spec_from_file_location(name,path)
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module
h=load_module("handoff_shared",HERE/"testnet-handoff-v11.py")
journal_module=load_module("mainnet_journal",HERE/"mainnet-journal-v1.py")
prepare=load_module("prepare_mainnet",HERE.parent/"bridge/prepare-mainnet-v9.py")
T=h.T
E=h.E
STAGE=h.STAGE
RUN=h.RUN
REPO=h.REPO
CAMPAIGN=h.CAMPAIGN
PREDECESSOR=h.PREDECESSOR
assert STAGE in (1,2) and REPO=="curveyield3/CurveYield-Chain"
assert PREDECESSOR.isdecimal() and PREDECESSOR!=RUN
CONFIG=os.environ["MAINNET_CONFIG"]
DEPLOYMENT=os.environ["MAINNET_DEPLOYMENT"]
if not re.fullmatch(r"bridge/config-v[0-9]+\.json",CONFIG) or not re.fullmatch(r"node/mainnet-[a-zA-Z0-9_-]+\.json",DEPLOYMENT):
    raise SystemExit("Invalid repository configuration path")
c=json.loads(pathlib.Path(CONFIG).read_text())
m=c["mainnet"]; d=m["deploymentPreparation"]; roles=d["roles"]; p=d["rollupParameters"]
assert (m["parentChainId"],m["childChainId"])==(42161,7333)
poster=prepare.address(roles["batchPoster"])
validator=prepare.address(roles["privateValidator"])
assert poster!=validator
plan=json.loads(pathlib.Path(DEPLOYMENT).read_text())
info=plan["chainInfo"]
if len(info)!=1 or info[0]["chain-id"]!=7333 or info[0]["parent-chain-id"]!=42161 or not info[0]["parent-chain-is-arbitrum"]:
    raise SystemExit("Invalid receipt-derived chain info")
r=info[0]["rollup"]; dep=plan["receiptDerived"]
h.PARENT=h.LOCAL_PARENT="http://127.0.0.1:4000/parent/evm/42161"
h.CHILD="http://127.0.0.1:8450"
h.INBOX=prepare.address(r["inbox"]).lower()
h.SEQUENCER_INBOX=prepare.address(r["sequencer-inbox"]).lower()
h.POSTER=poster.lower()
h.NODE="cy-mainnet-handoff"
h.DB=T/"mainnet-db"
RPC=h.LOCAL_PARENT
CHILD=h.CHILD
STATE=T/"mainnet-runtime"
STATE.mkdir(mode=0o700,exist_ok=True)
BASE=json.loads((HERE/"mainnet-private-v2.json").read_text())
NITRO_IMAGE="offchainlabs/nitro-node:v3.12.4-960ca0a@sha256:bb490fc886460c57f8d10f0cd8df9fc2180ba790583f0c35d89302d954218017"
ERPC_IMAGE="ghcr.io/erpc/erpc@sha256:1d0687aa7b8eb13253a5802e0d56e23a39a0add25b4defd22eeb4985ef654c5c"

def addr(x): return prepare.address(x)
def rpc(url,method,params=()): return h.rpc(url,method,params)
def call(to,sig,types=(),args=(),out="uint256"):
    data=prepare.data(sig,list(types),list(args))
    result=rpc(RPC,"eth_call",[{"to":to,"data":data},"latest"])
    return decode([out],bytes.fromhex(result[2:]))[0]
def same(a,b): return str(a).lower()==str(b).lower()
def job_epoch():
    jobs=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{RUN}/jobs"))
    matches=[j for j in jobs["jobs"] if j["name"]=="mainnet-startup" and j.get("started_at")]
    if len(matches)!=1: raise SystemExit("Cannot establish job start time")
    return datetime.datetime.fromisoformat(matches[0]["started_at"].replace("Z","+00:00")).timestamp()
def elapsed(): return time.time()-float((STATE/"job-start").read_text())
def evidence(name,scope):
    v=h.artifact(name+"-"+scope)
    if not v: return None
    rid,obj=v
    if obj["configSha"]!=os.environ["GITHUB_SHA"]: raise SystemExit("Handoff configuration revision changed")
    return rid,obj
def record(name,obj,scope=RUN):
    obj={"configSha":os.environ["GITHUB_SHA"],"chainId":7333,"run":RUN,"epoch":time.time(),**obj}
    h.publish(name+"-"+scope,obj)
    (E/(name+".json")).write_text(json.dumps(obj,indent=2)+"\n")
    return obj
# Begin successor preparation three hours before the hosted limit. Preserve
# the prior normal cutover at minute 270; reserve the last hour for the snapshot.
DISPATCH_MINUTE=180
HANDOFF_MINUTE=270
SNAPSHOT_MINUTE=300

def pull_image(image):
    # Pull separately so a transient registry failure cannot leave a partially
    # created container. Keep the exact approved image digest.
    for attempt in range(1,6):
        try:
            subprocess.run(["docker","pull",image],check=True,timeout=180)
            return
        except (subprocess.CalledProcessError,subprocess.TimeoutExpired):
            if attempt==5: raise
            print(f"Pinned image pull failed, retry {attempt}/4",flush=True)
            time.sleep(5*attempt)

def start_parent():
    # Reuse the existing eRPC candidate; remove the testnet network and
    # unprovisioned private URL, without writing credentials to the repository.
    router=yaml.safe_load((HERE.parent/"docs/parent-rpc-v2.yaml").read_text())
    project=router["projects"][0]
    project["networks"]=[n for n in project["networks"] if n["evm"]["chainId"]==42161]
    selected=[]
    private=os.environ.pop("BLOCKPI_ARBITRUM_ONE_RPC","").strip()
    for u in project["upstreams"]:
        if u["evm"]["chainId"]!=42161: continue
        if u["id"]=="blockpi-one":
            if not private: continue
            u["endpoint"]=private
        selected.append(u)
    project["upstreams"]=selected
    f=STATE/"erpc.yaml"
    f.write_text(yaml.safe_dump(router,sort_keys=False))
    f.chmod(0o444)
    pull_image(ERPC_IMAGE)
    h.shell("docker","run","-d","--name","cy-mainnet-parent","--network","host","--mount",f"type=bind,source={f},target=/root/erpc.yaml,readonly",ERPC_IMAGE)
    def ready():
        return True if h.num(RPC,"eth_chainId")==42161 else None
    h.wait("Arbitrum One parent routing",ready,pause=5)

def verify_parent():
    h.chaincheck(RPC,42161)
    # A public upstream can report an archive-token restriction as -32602
    # (not retried by the router). Fall back to the already configured official
    # Arbitrum endpoint for this historical read, preserving all receipt checks.
    def factory_receipt():
        for endpoint in (RPC,"https://arb1.arbitrum.io/rpc"):
            try:
                value=rpc(endpoint,"eth_getTransactionReceipt",[dep["transactionHash"]])
                if value: return value
            except (OSError,RuntimeError,ValueError) as e:
                print("Historical factory receipt provider retry: "+type(e).__name__,flush=True)
        return None
    receipt=h.wait("Actual historical factory receipt",factory_receipt,pause=5)
    tmp=STATE/"receipt.json"; tmp.write_text(json.dumps(receipt))
    actual=prepare.read_receipt(tmp,addr(p["factory"]),addr(dep["nativeToken"]),addr(roles["deploymentSender"]))
    if actual!=dep: raise SystemExit("Live factory receipt does not match deployment manifest")
    for a,b in ((r["rollup"],actual["rollup"]),(r["inbox"],actual["inbox"]),(r["bridge"],actual["bridge"]),(r["sequencer-inbox"],actual["sequencerInbox"]),(r["validator-wallet-creator"],actual["validatorWalletCreator"]),(r["stake-token"],actual["nativeToken"])):
        if not same(a,b): raise SystemExit("Chain info differs from live receipt")
    if int(r["deployed-at"])!=actual["deployedAt"]: raise SystemExit("Incorrect deployment block")
    rollup=addr(r["rollup"])
    checks=[
        call(rollup,"chainId()")==7333,
        same(call(rollup,"stakeToken()",out="address"),actual["nativeToken"]),
        same(call(rollup,"owner()",out="address"),actual["upgradeExecutor"]),
        call(rollup,"baseStake()")==int(p["baseStake"]),
        call(rollup,"validatorAfkBlocks()")==0,
        not call(rollup,"validatorWhitelistDisabled()",out="bool"),
        call(rollup,"isValidator(address)",["address"],[validator],"bool"),
        call(h.SEQUENCER_INBOX,"isBatchPoster(address)",["address"],[poster],"bool"),
    ]
    if not all(checks): raise SystemExit("Mainnet deployed roles or rollup parameters mismatch")
    for signer in (poster,validator):
        if h.num(RPC,"eth_getBalance",[signer,"latest"])<=0: raise SystemExit("Operational signer has no parent ETH")
    # Do not require an unused full stake balance on the successor after staking.
    # Native BoLD handles stake creation and existing on-chain stake recovery.

def runtime(active=False, flush=False):
    cfg=copy.deepcopy(BASE)
    # Nitro is local-only behind the journal; tunnel continues to use 8449.
    cfg["http"]["port"]=8450
    saved=json.loads((STATE/"active.json").read_text()) if flush else None
    cfg["chain"]["info-files"]=["/etc/curveyield/chain-info.json"]
    cfg["persistent"]["chain"]="/var/lib/curveyield/chain"
    cfg["persistent"]["global-config"]="/var/lib/curveyield/global"
    cfg["node"]["sequencer"]=active
    cfg["node"]["delayed-sequencer"]["enable"]=active and not flush
    # Only slot B opens a publication window, after the public origin is closed.
    cfg["node"]["batch-poster"]["enable"]=active and flush
    cfg["node"]["batch-poster"]["max-empty-batch-delay"]="1s" if flush else "0s"
    if flush:
        cfg["node"]["batch-poster"]["max-delay"]="0s"
        cfg["node"]["batch-poster"]["wait-for-max-delay"]=False
    cfg["node"]["staker"]["enable"]=active
    cfg["node"]["staker"]["use-smart-contract-wallet"]=False
    cfg["execution"]["sequencer"]["enable"]=active
    cfg["execution"]["forwarding-target"]="" if active else "null"
    if active:
        for env,expected,section in (("NODE_PRODUCTION_SIGNER",poster,"batch-poster"),("MAINNET_VALIDATOR_KEY",validator,"staker")):
            raw=(saved["node"][section]["parent-chain-wallet"]["private-key"] if flush else os.environ.pop(env,"")).strip()
            if not raw: raise SystemExit("Missing active signing credential: "+env)
            try:
                actual=Account.from_key(raw).address
            except (TypeError,ValueError):
                raise SystemExit("Invalid active signing credential: "+env) from None
            if actual!=expected: raise SystemExit("Active signer address mismatch: "+env)
            cfg["node"][section]["parent-chain-wallet"]={"private-key":raw.removeprefix("0x")}
    path=STATE/("active.json" if active else "observer.json")
    if path.exists(): path.chmod(0o600)
    path.write_text(json.dumps(cfg)); path.chmod(0o444)
    chain=STATE/"chain-info.json"
    if chain.exists():
        if json.loads(chain.read_text())!=info: raise SystemExit("Existing chain info differs from verified manifest")
    else:
        chain.write_text(json.dumps(info)); chain.chmod(0o444)
    h.DB.mkdir(exist_ok=True); h.DB.chmod(0o777)
    # Both observer and active generations use the same verified patched binary.
    binary=STATE/"nitro-genesis-fixed"
    expected=c["infrastructure"]["hosting"]["productionRuntime"]["validatorGenesisFix"]["artifact"]
    if not expected or not binary.is_file():
        raise SystemExit("Missing patched Nitro binary")
    with binary.open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!=expected["binarySha256"]:
            raise SystemExit("Mismatched patched Nitro binary")
    # The observer pulls the pinned Nitro image once; later generations reuse it.
    if subprocess.run(["docker","image","inspect",NITRO_IMAGE],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode:
        pull_image(NITRO_IMAGE)
    h.shell("docker","run","-d","--name",h.NODE,"--network","host",
            "--mount",f"type=bind,source={binary},target=/usr/local/bin/nitro,readonly",
            "--mount",f"type=bind,source={h.DB},target=/var/lib/curveyield",
            "--mount",f"type=bind,source={path},target=/etc/curveyield/nitro.json,readonly",
            "--mount",f"type=bind,source={chain},target=/etc/curveyield/chain-info.json,readonly",
            "--entrypoint","/usr/local/bin/nitro",NITRO_IMAGE,
            "--conf.file=/etc/curveyield/nitro.json",
            "--validation.wasm.allowed-wasm-module-roots","/home/user/nitro-legacy/machines,/home/user/target/machines")
def identity():
    if not h.running(): raise SystemExit("Mainnet Nitro exited")
    h.chaincheck(CHILD,7333)
    b=rpc(CHILD,"eth_getBlockByNumber",["0x0",False])
    if not b: return None
    g=json.loads((STATE/"genesis.json").read_text()) if (STATE/"genesis.json").exists() else None
    if g and (b["hash"]!=g["hash"] or b["stateRoot"]!=g["stateRoot"]):
        raise SystemExit("Mainnet genesis mismatch")
    return b
h.node_identity=identity
def synchronized():
    return identity() if rpc(CHILD,"eth_syncing") is False else None
def canonical():
    if not synchronized(): return None
    return h.published_head(1)
def match(check):
    if not synchronized(): return None
    b=h.block_ref(check["block"]["number"])
    if b is None: return None
    if b!=check["block"]: raise SystemExit("Canonical checkpoint mismatch")
    if h.batch_for(b["number"])!=check["batch"] or h.batch_count()<=check["batch"]: return None
    return True
def predecessor_complete():
    run=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{PREDECESSOR}"))
    if run["head_sha"]!=os.environ["GITHUB_SHA"]: raise SystemExit("Predecessor source revision differs")
    return run if run["status"]=="completed" else None
def pending_clear():
    for signer in (poster,validator):
        if h.num(RPC,"eth_getTransactionCount",[signer,"latest"])!=h.num(RPC,"eth_getTransactionCount",[signer,"pending"]): return None
    return True
def successor_runs(predecessor,stage):
    # Match the exact workflow inputs through the run title, plus the immutable
    # campaign revision and branch. Never count unrelated qualification jobs.
    title=f"CurveYield mainnet successor {CAMPAIGN}/{predecessor}/{stage}"
    runs=json.loads(h.gh("api","-X","GET",f"repos/{REPO}/actions/workflows/nitro-testnet-handoff.yml/runs",
        "-f","head_sha="+os.environ["GITHUB_SHA"],"-f","branch="+os.environ["GITHUB_REF_NAME"],
        "-f","event=workflow_dispatch","-f","per_page=100"))["workflow_runs"]
    return sorted((x for x in runs if x["display_title"]==title and x["head_sha"]==os.environ["GITHUB_SHA"]),
                  key=lambda x:x["id"])

def dispatch(predecessor=RUN,stage=3-STAGE):
    h.shell("gh","workflow","run","nitro-testnet-handoff.yml","--repo",REPO,
            "--ref",os.environ["GITHUB_REF_NAME"],"-f","profile=mainnet-startup",
            "-f","campaign="+CAMPAIGN,"-f","stage="+str(stage),"-f","predecessor="+predecessor,
            "-f","mainnet_config="+CONFIG,"-f","mainnet_deployment="+DEPLOYMENT)

def await_successor(cp):
    last_dispatch=0
    reported=set()
    while elapsed()<SNAPSHOT_MINUTE*60:
        identity()
        try:
            runs=successor_runs(RUN,3-STAGE)
            live=[x for x in runs if x["status"]!="completed"]
            for x in runs:
                if x["status"]=="completed" and x["id"] not in reported:
                    print(f"Successor {x['id']} completed: {x['conclusion']}",flush=True)
                    reported.add(x["id"])
            for x in live:
                rid=str(x["id"])
                v=evidence("mainnet-synced",rid)
                if v:
                    producer,sync=v
                    if producer!=rid or sync["predecessor"]!=RUN or sync["block"]!=cp["block"] or sync["batch"]!=cp["batch"]:
                        raise SystemExit("Replacement checkpoint mismatch")
                    if elapsed()>=HANDOFF_MINUTE*60:
                        return rid
            if not live and time.monotonic()-last_dispatch>=90:
                last_dispatch=time.monotonic()
                dispatch()
                print("Dispatched successor; monitoring its actual workflow state",flush=True)
        except (OSError,KeyError,ValueError,RuntimeError,subprocess.CalledProcessError) as e:
            print("Successor monitoring retry: "+str(e)[:160],flush=True)
        time.sleep(10)
    print("Successor not ready by snapshot deadline; preserving local chain state",flush=True)
    return None

def prior_activation(predecessor,stage):
    # A retry must never recover an older snapshot after another successor
    # has acquired active authority, even if that run later failed.
    for x in successor_runs(predecessor,stage):
        rid=str(x["id"])
        if rid!=RUN and evidence("mainnet-activation-started",rid):
            return rid
    return None

def retry_successor():
    # Called by the existing workflow only on failure. While the incumbent
    # is active it owns replacement dispatch. After release the failed,
    # never-activated successor can request its own replacement.
    if PREDECESSOR=="0" or evidence("mainnet-activation-started",RUN):
        return
    release=evidence("mainnet-release",PREDECESSOR)
    if not release:
        return
    deadline=time.monotonic()+300
    while not predecessor_complete():
        if time.monotonic()>=deadline:
            raise SystemExit("Incumbent still running; released snapshot remains preserved")
        time.sleep(10)
    if prior_activation(PREDECESSOR,STAGE):
        raise SystemExit("Another successor acquired active authority; recover that run instead")
    runs=successor_runs(PREDECESSOR,STAGE)
    if any(x["status"]!="completed" and str(x["id"])!=RUN for x in runs):
        return
    # Bound automatic retries of persistent post-release failures. The
    # incumbent's pre-release retry loop is separately deadline-bounded.
    cutoff=release[1]["epoch"]
    failures=[x for x in runs if x["status"]=="completed" and x["conclusion"]!="success"
              and datetime.datetime.fromisoformat(x["updated_at"].replace("Z","+00:00")).timestamp()>=cutoff]
    if len(failures)>=3:
        raise SystemExit("Three post-release successor failures; snapshot preserved for recovery")
    dispatch(PREDECESSOR,STAGE)
    print("Replacement dispatched for failed pre-activation successor",flush=True)

def capture_cycle_snapshot():
    # Copy only the existing approved Nitro database roots, never signer
    # configuration, private keys or runner environment. A clean stop is required.
    head=h.block_ref(h.num(CHILD,"eth_blockNumber"))
    if not head: raise SystemExit("Cannot establish pre-stop child head")
    genesis=json.loads((STATE/"genesis.json").read_text())
    layout=h.discover_databases()
    h.clean_stop()
    h.SNAP.mkdir(exist_ok=False)
    archive=h.SNAP/"snapshot.tar.gz"
    dirs=[str(pathlib.PurePosixPath(layout["instance"])/name) for name in layout["dirs"]]
    h.shell("sudo","tar","--numeric-owner","-czf",str(archive),"-C",str(h.DB/"chain"),*dirs)
    h.shell("sudo","chown",f"{os.getuid()}:{os.getgid()}",str(archive))
    h.inspect_archive(archive,layout)
    manifest={"version":1,"campaign":CAMPAIGN,"run":RUN,"chainId":7333,"parentChainId":42161,
              "configSha":os.environ["GITHUB_SHA"],"genesis":genesis,"block":head,"layout":layout,
              "bytes":archive.stat().st_size,"sha256":h.file_digest(archive)}
    (h.SNAP/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    return manifest

def restore_cycle_snapshot(manifest):
    if (manifest["version"]!=1 or manifest["run"]!=PREDECESSOR or manifest["campaign"]!=CAMPAIGN
        or manifest["chainId"]!=7333 or manifest["parentChainId"]!=42161
        or manifest["configSha"]!=os.environ["GITHUB_SHA"]
        or manifest["genesis"]!=json.loads((STATE/"genesis.json").read_text())):
        raise SystemExit("Snapshot identity differs from predecessor release")
    name="mainnet-cycle-snapshot-"+PREDECESSOR
    h.SNAP.mkdir(exist_ok=False)
    archive=h.SNAP/"snapshot.tar.gz"
    layout=manifest["layout"]
    try:
        h.gh("run","download",PREDECESSOR,"--name",name,"--dir",str(h.SNAP),"--repo",REPO)
        if (json.loads((h.SNAP/"manifest.json").read_text())!=manifest
            or archive.stat().st_size!=manifest["bytes"] or h.file_digest(archive)!=manifest["sha256"]):
            raise ValueError("Predecessor snapshot integrity mismatch")
        h.inspect_archive(archive,layout)
    except (OSError,ValueError,KeyError,RuntimeError,subprocess.CalledProcessError,SystemExit):
        # The observer has not been stopped or modified. An unavailable or
        # invalid snapshot is never restored; parent+journal is independent.
        shutil.rmtree(h.SNAP)
        print("Snapshot unavailable or invalid; use parent and durable transaction journal",flush=True)
        return
    # The observer was needed only to prove the published checkpoint.
    # Replace that disposable local database with the verified stopped snapshot.
    h.clean_stop()
    h.shell("sudo","rm","-rf","--",str(h.DB))
    h.DB.mkdir(); h.DB.chmod(0o777)
    root=h.DB/"chain"; root.mkdir(); root.chmod(0o777)
    dest=root/pathlib.PurePosixPath(layout["instance"])
    dest.mkdir(parents=True,exist_ok=True)
    h.shell("sudo","chown",f'{layout["uid"]}:{layout["gid"]}',str(dest))
    h.shell("sudo","chmod",layout["mode"],str(dest))
    h.shell("sudo","tar","--numeric-owner","--same-owner","-xzf",str(archive),"-C",str(root))
    (STATE/"restored-snapshot.json").write_text(json.dumps(manifest))
    # This copy is no longer needed locally; the immutable predecessor artifact remains.
    archive.unlink()
    (h.SNAP/"manifest.json").unlink()
    h.SNAP.rmdir()

def snapshot_matches(manifest):
    if not identity(): return None
    b=h.block_ref(manifest["block"]["number"])
    if b is None: return None
    if b!=manifest["block"]: raise SystemExit("Unpublished child checkpoint differs from snapshot")
    return True

def journal_cutover():
    # One-time migration of the pre-journal incumbent, never a general
    # cancellation mechanism. The public adapter must already refuse raw
    # writes while leaving reads available on both mainnet aliases.
    old="46763729425"
    old_sha="f19b6b5cd64eb55db70f0ea132d87371dff4f75f"
    incumbent=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{old}"))
    if incumbent["head_sha"]!=old_sha or incumbent["head_branch"]!="mainnet-batch-cycle-v1" or incumbent["status"]!="in_progress":
        raise SystemExit("Pre-journal incumbent changed; no cancellation performed")
    origins=("https://rpc.curveyield.org","https://rpc.curveyield.com")
    def paused():
        for url in origins:
            v=h.public_json(url+"/health")
            if not v or v.get("writesPaused") is not True or v.get("maintenance")!="durable-journal-cutover" or v.get("status")!="ready" or int(v["chainId"],16)!=7333:
                raise SystemExit("Mainnet write pause not established; no cancellation performed")
    paused()
    # The old Worker upstream request timeout is 12 seconds. Wait for
    # existing submissions to finish and verify state after admission closes.
    time.sleep(30)
    paused()
    transition=d["rpcOrigin"]["earlyTransition"]
    checkpoint=transition["checkpoint"]["block"]
    url=origins[0]+"/"
    def public_rpc(method,params):
        # Reuse the scanner's established public RPC client identity; do not
        # send private origin credentials or modify the shared parent client.
        q=h.urllib.request.Request(url,data=json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params}).encode(),
            headers={"Content-Type":"application/json","User-Agent":"CurveYield-Scan-Verifier/1"})
        with h.urllib.request.urlopen(q,timeout=25) as response: result=json.load(response)
        if "result" not in result: raise RuntimeError("Cutover RPC "+method+" failed: "+str(result.get("error",{}).get("code")))
        return result["result"]
    def inspect_head():
        b=public_rpc("eth_getBlockByNumber",[hex(checkpoint["number"]),False])
        if not b or any(b[k]!=checkpoint[k] for k in ("hash","stateRoot","receiptsRoot","transactionsRoot")):
            raise SystemExit("Published checkpoint changed; no cancellation performed")
        g=public_rpc("eth_getBlockByNumber",["0x0",False])
        if not g or g["hash"]!=transition["incumbentGenesis"]["hash"]:
            raise SystemExit("Genesis differs; no cancellation performed")
        head=int(public_rpc("eth_blockNumber",[]),16)
        for n in range(checkpoint["number"]+1,head+1):
            block=public_rpc("eth_getBlockByNumber",[hex(n),True])
            if not block: raise SystemExit("Cannot reconcile incumbent block")
            for tx in block["transactions"]:
                if tx["type"]!="0x6a" or tx["from"].lower()!="0x00000000000000000000000000000000000a4b05":
                    raise SystemExit("Unjournaled non-system transaction exists; preserve it before cutover")
        pending=public_rpc("eth_getBlockByNumber",["pending",True])
        if pending and any(t["type"]!="0x6a" for t in pending.get("transactions",[])):
            raise SystemExit("Pending user transaction exists; no cancellation performed")
        for account in (addr(roles["deploymentSender"]),poster,validator):
            if public_rpc("eth_getTransactionCount",[account,"latest"])!=public_rpc("eth_getTransactionCount",[account,"pending"]):
                raise SystemExit("Pending operational transaction exists; no cancellation performed")
        return head
    first=inspect_head()
    time.sleep(10)
    paused()
    second=inspect_head()
    if first!=second: raise SystemExit("Incumbent head changed during cutover; no cancellation performed")
    if json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{old}"))["status"]!="in_progress":
        raise SystemExit("Incumbent workflow changed before cancellation")
    record("mainnet-journal-cutover",{"incumbent":old,"publishedCheckpoint":checkpoint,"lastHead":second,"unjournaledUserTransactions":0})
    h.shell("gh","run","cancel",old,"--repo",REPO)
    deadline=time.monotonic()+180
    while time.monotonic()<deadline:
        v=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{old}"))
        if v["status"]=="completed":
            print("Pre-journal incumbent stopped after verified lossless write quiescence",flush=True)
            return
        time.sleep(5)
    raise SystemExit("Incumbent cancellation not confirmed; do not activate")

def init():
    (STATE/"job-start").write_text(str(job_epoch()))
    # Two alternating slots, with immutable evidence scoped to each run.
    # Only a fresh campaign may start without a predecessor.
    if PREDECESSOR=="0":
        if STAGE!=1 or CAMPAIGN!=RUN: raise SystemExit("Initial run must use slot 1 and its own campaign ID")
        runs=json.loads(h.gh("api",f"repos/{REPO}/actions/workflows/nitro-testnet-handoff.yml/runs?per_page=100"))["workflow_runs"]
        for rr in runs:
            if str(rr["id"])==RUN or rr["status"]=="completed": continue
            jobs=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{rr['id']}/jobs"))["jobs"]
            if any(x["name"]=="mainnet-startup" and x["status"]!="completed" for x in jobs):
                raise SystemExit("Another mainnet startup job is already active or queued")
    start_parent()
    verify_parent()
    runtime(False)
    g=h.wait("Receipt-derived mainnet observer readiness",identity)
    ref={"hash":g["hash"],"stateRoot":g["stateRoot"]}
    if PREDECESSOR=="0":
        transition=d.get("rpcOrigin",{}).get("earlyTransition")
        if transition:
            if ref!=transition["incumbentGenesis"]: raise SystemExit("Early transition genesis mismatch")
            def recovered():
                x=canonical()
                if not x or x["parentBatchCount"]<transition["minimumParentBatchCount"] or not pending_clear(): return None
                if transition.get("checkpoint") and not match(transition["checkpoint"]): return None
                return x
            recovered_head=h.wait("Early transition published state and drained operational nonces",recovered)
            record("mainnet-recovery",{"incumbent":transition["incumbentRunId"],"checkpoint":recovered_head})
    else:
        rid,first=h.wait("Incumbent genesis evidence",lambda:evidence("mainnet-genesis",PREDECESSOR))
        if rid!=PREDECESSOR or first["slot"]!=3-STAGE or any(first[k]!=v for k,v in ref.items()): raise SystemExit("Independent genesis or predecessor slot mismatch")
    record("mainnet-genesis",{**ref,"slot":STAGE,"predecessor":PREDECESSOR})
    (STATE/"genesis.json").write_text(json.dumps(ref))
    if PREDECESSOR!="0":
        rid,check=h.wait("Incumbent published checkpoint",lambda:evidence("mainnet-checkpoint",PREDECESSOR))
        if rid!=PREDECESSOR: raise SystemExit("Unexpected checkpoint producer")
        h.wait("Independent canonical checkpoint recovery",lambda:match(check))
        # Each attempt owns an immutable record; a failed attempt cannot
        # prevent a replacement from recording its own synchronization.
        record("mainnet-synced",{"predecessor":PREDECESSOR,"block":check["block"],"batch":check["batch"]})
        done=h.wait("Incumbent job terminated",predecessor_complete)
        release=evidence("mainnet-release",PREDECESSOR)
        # Journal-backed runs can recover from the parent plus signed intents
        # even when an unexpected timeout prevented snapshot/release publication.
        rel=release[1] if release else None
        if release and release[0]!=PREDECESSOR: raise SystemExit("Unexpected incumbent release")
        # An assigned successor may be replaced only before activation.
        # An unassigned deadline release is safe for a synchronized successor
        # on this exact campaign/revision and alternating slot.
        if not any(str(x["id"])==RUN for x in successor_runs(PREDECESSOR,STAGE)):
            raise SystemExit("Successor workflow identity mismatch")
        if rel and rel["successor"] not in (None,RUN):
            assigned=next((x for x in successor_runs(PREDECESSOR,STAGE) if str(x["id"])==rel["successor"]),None)
            if not assigned or assigned["status"]!="completed" or assigned["conclusion"]=="success":
                raise SystemExit("Assigned successor has not failed")
        if prior_activation(PREDECESSOR,STAGE):
            raise SystemExit("Another successor already acquired active authority")
        if rel: h.wait("Final incumbent canonical head",lambda:match(rel))
        h.wait("Successor canonical state and no pending operational nonces",lambda:canonical() if pending_clear() else None)
        if STAGE==2 and rel and rel.get("snapshot"):
            restore_cycle_snapshot(rel["snapshot"])
        elif STAGE==1 and rel and rel.get("snapshot"):
            raise SystemExit("Slot B release must be published before slot A promotion")
        # If no release or A snapshot exists, activation replays the durable
        # journal from independently verified parent state before opening RPC.
        record("mainnet-promotion-ready",{"predecessor":PREDECESSOR,"predecessorConclusion":done["conclusion"],"releaseRecorded":bool(rel),"checkpoint":check["block"]})
def start_origin(token):
    if not token: return None
    # Named tunnel must already be configured with Access and localhost-only RPC ingress.
    binary=T/"cloudflared-mainnet"
    with binary.open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!="97bb3b02d23a5980fc9c15a1a270e692da1923f103f920d5b16d4931d5ab55e7":
            raise SystemExit("Cloudflared binary digest mismatch")
    env={"PATH":os.environ.get("PATH","/usr/bin:/bin"),"TUNNEL_TOKEN":token}
    proc=subprocess.Popen([str(binary),"tunnel","--no-autoupdate","run"],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    def stop():
        if proc.poll() is None:
            proc.terminate()
            try: proc.wait(timeout=10)
            except subprocess.TimeoutExpired: proc.kill(); proc.wait()
    atexit.register(stop)
    return stop

def activate():
    tunnel_token=os.environ.pop("MAINNET_TUNNEL_TOKEN","").strip()
    if PREDECESSOR!="0" and not (E/"mainnet-promotion-ready.json").exists(): raise SystemExit("Successor has not established release and canonical state")
    restored=STATE/"restored-snapshot.json"
    if not restored.exists(): h.clean_stop()
    verify_parent()
    record("mainnet-activation-started",{"slot":STAGE,"predecessor":PREDECESSOR})
    runtime(True)
    h.wait("Active authorized Nitro and BoLD readiness",identity)
    if restored.exists():
        h.wait("Restored unpublished child checkpoint",lambda:snapshot_matches(json.loads(restored.read_text())))
    journal=journal_module.Journal(CHILD,T)
    journal.recover()
    stop_journal=journal.start()
    atexit.register(stop_journal)
    record("mainnet-active-"+str(STAGE),{"batchPoster":poster,"validator":validator,"elapsedSeconds":elapsed(),"journalBranch":journal_module.BRANCH,"journalEntries":len(journal.entries)})
    stop_origin=start_origin(tunnel_token)
    del tunnel_token
    while elapsed()<DISPATCH_MINUTE*60:
        identity(); time.sleep(10)
    dispatch_at=time.time()
    cp=None
    while elapsed()<SNAPSHOT_MINUTE*60:
        try:
            cp=canonical()
            if cp: break
        except (OSError,KeyError,ValueError,RuntimeError,subprocess.CalledProcessError) as e:
            print("Published checkpoint retry: "+str(e)[:160],flush=True)
        time.sleep(10)
    rid=None
    if cp:
        record("mainnet-checkpoint",{"block":cp["block"],"batch":cp["batch"],"dispatchEpoch":dispatch_at,"elapsedSeconds":elapsed()})
        rid=await_successor(cp)
    if stop_origin: stop_origin()
    atexit.unregister(stop_journal)
    stop_journal()
    # Persist a clean checkpoint before the artifact upload and any B publication.
    # This also retains unpublished state if the B batch poster cannot finish.
    snapshot=capture_cycle_snapshot()
    (STATE/"cycle-handoff.json").write_text(json.dumps({"successor":rid,"checkpoint":cp,"snapshot":snapshot,"dispatchEpoch":dispatch_at}))

def finish():
    # The workflow uploads the snapshot before entering this step. No publication
    # happens during A, or during the public serving interval of B.
    state=json.loads((STATE/"cycle-handoff.json").read_text())
    snapshot=state["snapshot"]
    cp=state["checkpoint"]
    if not cp:
        raise SystemExit("No canonical parent checkpoint before deadline; clean snapshot uploaded for recovery")
    if h.file_digest(h.SNAP/"snapshot.tar.gz")!=snapshot["sha256"]:
        raise SystemExit("Local cycle snapshot changed before release")
    if STAGE==1 or snapshot["block"]["number"]==cp["block"]["number"]:
        # No new blocks: skip the publication runtime entirely, even in slot B.
        f=cp
    else:
        # Native Nitro posts only if its message count exceeds the posted
        # message count; no empty transaction when no new blocks exist.
        # Shut the delayed sequencer off during this window and leave RPC closed
        # so incoming activity cannot move the target while publication drains.
        runtime(True,flush=True)
        h.wait("Slot B restored publication target",lambda:snapshot_matches(snapshot))
        def final():
            x=canonical()
            return x if x and x["block"]["number"]==x["observedLatest"] else None
        f=h.wait("Slot B published final head",final)
        h.clean_stop()
    h.wait("Incumbent operational pending nonce drain",pending_clear)
    record("mainnet-release",{"successor":state["successor"],"block":f["block"],"batch":f["batch"],
          **({"snapshot":snapshot} if STAGE==1 else {}),
          "elapsedSeconds":elapsed(),"dispatchToReleaseSeconds":time.time()-state["dispatchEpoch"]})
    # If every candidate failed while the snapshot was being uploaded or
    # slot B was publishing, a new candidate can consume the durable release.
    if not any(x["status"]!="completed" for x in successor_runs(RUN,3-STAGE)):
        dispatch()

def cleanup():
    # Do not print private configuration, environment, or full docker inspect.
    subprocess.run(["docker","rm","-f",h.NODE,"cy-mainnet-parent"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    for n in ("active.json","erpc.yaml"):
        (STATE/n).unlink(missing_ok=True)

if __name__=="__main__": {"init":init,"activate":activate,"finish":finish,"cleanup":cleanup,"retry-successor":retry_successor,"journal-cutover":journal_cutover}[sys.argv[1]]()
