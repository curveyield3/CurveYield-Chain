#!/usr/bin/env python3
"""Finite mainnet startup specialization of the proven two-node handoff.

Uses the existing testnet handoff transport/checkpoint/receipt helpers.
No testnet credentials, test transaction driver, or disposable parent.
Actual execution is explicitly dispatched after deployment; never on push.
"""
import atexit, copy, datetime, hashlib, importlib.util, json, os, pathlib, re, subprocess, sys, time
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
prepare=load_module("prepare_mainnet",HERE.parent/"bridge/prepare-mainnet-v9.py")
T=h.T
E=h.E
STAGE=h.STAGE
RUN=h.RUN
REPO=h.REPO
CAMPAIGN=h.CAMPAIGN
PREDECESSOR=h.PREDECESSOR
assert STAGE in (1,2) and REPO=="curveyield3/CurveYield-Chain"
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
h.CHILD="http://127.0.0.1:8449"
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
def evidence(name):
    v=h.artifact(name)
    if not v: return None
    rid,obj=v
    if obj["configSha"]!=os.environ["GITHUB_SHA"]: raise SystemExit("Handoff configuration revision changed")
    return rid,obj
def record(name,obj):
    obj={"configSha":os.environ["GITHUB_SHA"],"chainId":7333,"run":RUN,"epoch":time.time(),**obj}
    h.publish(name,obj)
    (E/(name+".json")).write_text(json.dumps(obj,indent=2)+"\n")
    return obj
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
    h.shell("docker","run","-d","--name","cy-mainnet-parent","--network","host","--mount",f"type=bind,source={f},target=/root/erpc.yaml,readonly",ERPC_IMAGE)
    def ready():
        return True if h.num(RPC,"eth_chainId")==42161 else None
    h.wait("Arbitrum One parent routing",ready,pause=5)

def verify_parent():
    h.chaincheck(RPC,42161)
    receipt=rpc(RPC,"eth_getTransactionReceipt",[dep["transactionHash"]])
    if not receipt: raise SystemExit("Missing actual factory receipt")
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

def runtime(active=False):
    cfg=copy.deepcopy(BASE)
    cfg["chain"]["info-files"]=["/etc/curveyield/chain-info.json"]
    cfg["persistent"]["chain"]="/var/lib/curveyield/chain"
    cfg["persistent"]["global-config"]="/var/lib/curveyield/global"
    cfg["node"]["sequencer"]=active
    cfg["node"]["delayed-sequencer"]["enable"]=active
    cfg["node"]["batch-poster"]["enable"]=active
    cfg["node"]["staker"]["enable"]=active
    cfg["node"]["staker"]["use-smart-contract-wallet"]=False
    cfg["execution"]["sequencer"]["enable"]=active
    cfg["execution"]["forwarding-target"]="" if active else "null"
    if active:
        for env,expected,section in (("NODE_PRODUCTION_SIGNER",poster,"batch-poster"),("MAINNET_VALIDATOR_KEY",validator,"staker")):
            raw=os.environ.pop(env,"").strip()
            if not raw: raise SystemExit("Missing active signing credential: "+env)
            try:
                actual=Account.from_key(raw).address
            except (TypeError,ValueError):
                raise SystemExit("Invalid active signing credential: "+env) from None
            if actual!=expected: raise SystemExit("Active signer address mismatch: "+env)
            cfg["node"][section]["parent-chain-wallet"]={"private-key":raw.removeprefix("0x")}
    path=STATE/("active.json" if active else "observer.json")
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
def dispatch():
    h.shell("gh","workflow","run","nitro-testnet-handoff.yml","--repo",REPO,
            "--ref",os.environ["GITHUB_REF_NAME"],"-f","profile=mainnet-startup",
            "-f","campaign="+CAMPAIGN,"-f","stage=2","-f","predecessor="+RUN,
            "-f","mainnet_config="+CONFIG,"-f","mainnet_deployment="+DEPLOYMENT)
def init():
    (STATE/"job-start").write_text(str(job_epoch()))
    # Keep a single finite two-generation campaign. Stage 2 must identify
    # the actual stage-1 predecessor and use its immutable evidence branch.
    if STAGE==1:
        if PREDECESSOR!="0" or CAMPAIGN!=RUN: raise SystemExit("Stage 1 uses its own run ID as campaign")
        runs=json.loads(h.gh("api",f"repos/{REPO}/actions/workflows/nitro-testnet-handoff.yml/runs?per_page=100"))["workflow_runs"]
        for rr in runs:
            if str(rr["id"])==RUN or rr["status"]=="completed": continue
            jobs=json.loads(h.gh("api",f"repos/{REPO}/actions/runs/{rr['id']}/jobs"))["jobs"]
            if any(x["name"]=="mainnet-startup" and x["status"]!="completed" for x in jobs):
                raise SystemExit("Another mainnet startup job is already active or queued")
    else:
        if PREDECESSOR!=CAMPAIGN or PREDECESSOR==RUN: raise SystemExit("Invalid predecessor")
    start_parent()
    verify_parent()
    runtime(False)
    g=h.wait("Receipt-derived mainnet observer readiness",identity)
    ref={"hash":g["hash"],"stateRoot":g["stateRoot"]}
    if STAGE==1:
        transition=d.get("rpcOrigin",{}).get("earlyTransition")
        if transition:
            if ref!=transition["incumbentGenesis"]: raise SystemExit("Early transition genesis mismatch")
            def recovered():
                x=canonical()
                return x if x and x["parentBatchCount"]>=transition["minimumParentBatchCount"] and pending_clear() else None
            recovered_head=h.wait("Early transition published state and drained operational nonces",recovered)
            record("mainnet-recovery",{"incumbent":transition["incumbentRunId"],"checkpoint":recovered_head})
        record("mainnet-genesis",ref)
    else:
        rid,first=h.wait("Incumbent genesis evidence",lambda:evidence("mainnet-genesis"))
        if rid!=PREDECESSOR or any(first[k]!=v for k,v in ref.items()): raise SystemExit("Independent genesis mismatch")
    (STATE/"genesis.json").write_text(json.dumps(ref))
    if STAGE==2:
        rid,check=h.wait("Incumbent published checkpoint",lambda:evidence("mainnet-checkpoint"))
        if rid!=PREDECESSOR: raise SystemExit("Unexpected checkpoint producer")
        h.wait("Independent canonical checkpoint recovery",lambda:match(check))
        record("mainnet-synced",{"predecessor":PREDECESSOR,"block":check["block"],"batch":check["batch"]})
        done=h.wait("Incumbent job terminated",predecessor_complete)
        release=evidence("mainnet-release")
        if release:
            rid,rel=release
            if rid!=PREDECESSOR or rel["successor"]!=RUN: raise SystemExit("Unexpected incumbent release")
            h.wait("Final incumbent canonical head",lambda:match(rel))
        elif done["conclusion"] not in ("timed_out","cancelled","failure"):
            raise SystemExit("Incumbent ended without release evidence")
        # On hosted-job interruption, recover the published state, never
        # promote an unsynchronized observer or overlap active processes.
        h.wait("Successor canonical state and no pending operational nonces",lambda:canonical() if pending_clear() else None)
        record("mainnet-promotion-ready",{"predecessor":PREDECESSOR,"predecessorConclusion":done["conclusion"],"releaseRecorded":bool(release),"checkpoint":check["block"]})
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
    if STAGE==2 and not (E/"mainnet-promotion-ready.json").exists(): raise SystemExit("Successor has not established release and canonical state")
    h.clean_stop()
    verify_parent()
    runtime(True)
    h.wait("Active authorized Nitro and BoLD readiness",identity)
    active_at=time.time()
    record("mainnet-active-"+str(STAGE),{"batchPoster":poster,"validator":validator,"elapsedSeconds":elapsed()})
    stop_origin=start_origin(tunnel_token)
    del tunnel_token
    if STAGE==1:
        while elapsed()<270*60:
            identity(); time.sleep(10)
        dispatch()
        dispatch_at=time.time()
        cp=h.wait("Published incumbent checkpoint",canonical)
        record("mainnet-checkpoint",{"block":cp["block"],"batch":cp["batch"],"dispatchEpoch":dispatch_at,"elapsedSeconds":elapsed()})
        rid,sync=h.wait("Successor synchronized",lambda:evidence("mainnet-synced"))
        if sync["predecessor"]!=RUN or sync["block"]!=cp["block"] or sync["batch"]!=cp["batch"]: raise SystemExit("Replacement checkpoint mismatch")
        def final():
            x=canonical()
            # No intentional unposted child state at transfer.
            return x if x and x["block"]["number"]==x["observedLatest"] else None
        f=h.wait("Incumbent published final head",final)
        if stop_origin: stop_origin()
        h.clean_stop()
        h.wait("Incumbent operational pending nonce drain",pending_clear)
        record("mainnet-release",{"successor":rid,"block":f["block"],"batch":f["batch"],"elapsedSeconds":elapsed(),"dispatchToReleaseSeconds":time.time()-dispatch_at})
    else:
        # Final finite generation: no successor. End after the planned
        # five-hour job target, with a bounded active observation interval
        # if handover was late; hosted job limit remains the actual ceiling.
        end=max(float((STATE/"job-start").read_text())+300*60,active_at+300)
        while time.time()<end:
            identity(); time.sleep(10)
        f=h.wait("Final generation published state",canonical)
        if stop_origin: stop_origin()
        h.clean_stop()
        h.wait("Final operational pending nonce drain",pending_clear)
        record("mainnet-final",{"block":f["block"],"batch":f["batch"],"elapsedSeconds":elapsed()})
def cleanup():
    # Do not print private configuration, environment, or full docker inspect.
    subprocess.run(["docker","rm","-f",h.NODE,"cy-mainnet-parent"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    for n in ("active.json","erpc.yaml"):
        (STATE/n).unlink(missing_ok=True)

if __name__=="__main__": {"init":init,"activate":activate,"cleanup":cleanup}[sys.argv[1]]()
