#!/usr/bin/env python3
"""Deployment rehearsal on loopback-only fork and disposable Nitro child.
All governance, deployment and operator accounts are fresh local fixtures.
No production credentials or production transaction submissions.
"""
import json, os, time, pathlib, subprocess, sys, urllib.request, hashlib, zipfile
from eth_account import Account
from eth_utils import keccak, to_checksum_address
from eth_abi import encode, decode
root=pathlib.Path.cwd()
tmp=pathlib.Path(os.environ["ROLLOUT_TMP"])
ev=root/"evidence"
parent="http://127.0.0.1:18545"
child="http://127.0.0.1:8649"
def read(p): return json.loads(pathlib.Path(p).read_text())
def write(p,x): pathlib.Path(p).write_text(json.dumps(x,indent=2)+"\n")
def rpc(url,method,params=[]):
    assert url in (parent,child)
    req=urllib.request.Request(url,data=json.dumps(dict(jsonrpc="2.0",id=1,method=method,params=params)).encode(),headers={"Content-Type":"application/json"})
    with urllib.request.urlopen(req,timeout=90) as r: j=json.load(r)
    if "error" in j: raise RuntimeError(f"{method}: {j['error']}")
    return j["result"]
def n(x): return int(x,16) if isinstance(x,str) and x.startswith("0x") else int(x)
def balance(url,a): return n(rpc(url,"eth_getBalance",[a,"latest"]))
def wait(label,fn,seconds=180):
    end=time.monotonic()+seconds
    while time.monotonic()<end:
        try:
            v=fn()
            if v: return v
        except Exception as e: print(label, str(e),flush=True)
        time.sleep(2)
    raise RuntimeError(label+" timed out")
def call(url,to,signature,types=[],args=[],out="address"):
    data="0x"+(keccak(text=signature)[:4]+encode(types,args)).hex()
    return decode([out],bytes.fromhex(rpc(url,"eth_call",[{"to":to,"data":data},"latest"])[2:]))[0]
assert n(rpc(parent,"eth_chainId"))==42161
rpc(parent,"anvil_nodeInfo")
cfg=read(root/"bridge/config-v91.json")
d=cfg["mainnet"]["deploymentPreparation"]
roles=d["roles"]
primary,gov,owner,poster,validator=[Account.create() for _ in range(5)]
cap=int(d["currentFunding"]["deploymentFeePolicy"]["fixedMaxFeePerGasWei"])
budget=int(d["currentFunding"]["deploymentFeePolicy"]["activeCeilingWei"])
roles.update(deploymentSender=primary.address,parentGovernanceOwner=gov.address,tokenMintAuthority=gov.address,initialMintRecipient=gov.address,pricerOwner=gov.address,childInitialChainOwner=owner.address,batchPoster=poster.address,sequencerOperator=poster.address,privateValidator=validator.address)
d["rollupParameters"].update(owner=gov.address,initialChainOwner=owner.address,loserStakeEscrow=gov.address,batchPosters=[poster.address],validators=[validator.address])
d["unsignedDeploymentPlan"]["steps"][3]["config"]["chainConfig"]["arbitrum"]["InitialChainOwner"]=owner.address
write(tmp/"fixture-config.json",cfg)
# Local simulation balances must not constrain measurement. Production budget is reporting-only.
fixture_eth=10_000*10**18
for account in (primary,gov,poster,validator):
    rpc(parent,"anvil_setBalance",[account.address,hex(fixture_eth)])
fork=read(ev/"parent-fork-block.json")
if "data" in fork: fork=fork["data"]
base=n(fork["baseFeePerGas"])
# Check the actual sealed local headers, not transformed RPC responses.
fork_mix=bytes.fromhex(fork["mixHash"][2:])
fork_version=int.from_bytes(fork_mix[16:24],"big")
assert len(fork_mix)==32 and fork_version>0 and n(fork["difficulty"])==1
header_evidence=[]
def verify_header(block_hash):
    h=rpc(parent,"eth_getBlockByHash",[block_hash,False])
    b=rpc(parent,"eth_getBlockByNumber",[h["number"],False])
    mix=bytes.fromhex(h["mixHash"][2:])
    l1=n(h["l1BlockNumber"])
    assert h["hash"]==block_hash==b["hash"],"Inconsistent local block identity"
    assert len(bytes.fromhex(h["extraData"][2:]))==32 and n(h["difficulty"])==1 and len(mix)==32,"Missing native ArbOS header metadata"
    assert int.from_bytes(mix[16:24],"big")==fork_version,"Unexpected simulated ArbOS version"
    assert int.from_bytes(mix[8:16],"big")==l1,"ArbOS header / EVM block number mismatch"
    assert n(h["number"])>n(fork["number"]),"Expected locally mined fork block"
    header_evidence.append({"rpcBlock":n(h["number"]),"evmBlock":l1,"header":h})
    write(ev/"parent-header-evidence.json",header_evidence)
    return l1

def verify_delayed_accumulators(bridge):
    # Compare the unmodified bridge's commitments with the exact input fields
    # Nitro reads from the sealed local headers.
    topic="0x"+keccak(text="MessageDelivered(uint256,bytes32,address,uint8,address,bytes32,uint256,uint64)").hex()
    logs=rpc(parent,"eth_getLogs",[{"address":bridge,"fromBlock":hex(n(fork["number"])+1),"toBlock":"latest","topics":[topic]}])
    count=call(parent,bridge,"delayedMessageCount()",out="uint256")
    assert len(logs)==count and count>0,"Incomplete delayed message event history"
    checks=[]
    previous=bytes(32)
    for i,l in enumerate(logs):
        seq=n(l["topics"][1])
        before=bytes.fromhex(l["topics"][2][2:])
        inbox,kind,sender,payload_hash,fee,stamp=decode(["address","uint8","address","bytes32","uint256","uint64"],bytes.fromhex(l["data"][2:]))
        l1=verify_header(l["blockHash"])
        assert seq==i and before==previous
        packed=bytes([kind])+bytes.fromhex(sender[2:])+l1.to_bytes(8,"big")+stamp.to_bytes(8,"big")+seq.to_bytes(32,"big")+fee.to_bytes(32,"big")+payload_hash
        reconstructed=keccak(before+keccak(packed))
        stored=call(parent,bridge,"delayedInboxAccs(uint256)",["uint256"],[seq],"bytes32")
        checks.append({"message":seq,"blockHash":l["blockHash"],"rpcBlock":n(l["blockNumber"]),"evmBlock":l1,"stored":"0x"+stored.hex(),"reconstructed":"0x"+reconstructed.hex(),"match":stored==reconstructed})
        write(ev/"delayed-accumulator-evidence.json",checks)
        assert stored==reconstructed,"Delayed inbox header commitment mismatch"
        previous=stored
    print("DELAYED_ACCUMULATORS_MATCH",len(checks),flush=True)
write(ev/"rollout-context.json",{"forkBlock":n(fork["number"]),"forkHash":fork["hash"],"forkBaseFeeWei":str(base),"feeCapWei":str(cap),"productionBudgetReferenceWei":str(budget),"simulationFundingWeiPerAccount":str(fixture_eth),"simulationBudgetEnforced":False,"simulationAddresses":{k:roles[k] for k in ("deploymentSender","parentGovernanceOwner","childInitialChainOwner","batchPoster","privateValidator")},"scope":"Current Arbitrum One state; disposable EOA governance replaces Safe for rehearsal; operating accounts separately funded only on fork; actual local Nitro child. Anvil receipt fees exclude real L1 posting charges."})
receipts=[]
def send(url,ident,account,to,data="0x",value=0,group="primary"):
    is_parent=url==parent
    price=cap if is_parent else 2*n(rpc(child,"eth_gasPrice"))
    if is_parent: rpc(parent,"anvil_setNextBlockBaseFeePerGas",[hex(base)])
    nonce=n(rpc(url,"eth_getTransactionCount",[account.address,"pending"]))
    tx=dict(chainId=42161 if is_parent else 7333,type=2,nonce=nonce,data=data,value=value,maxFeePerGas=price,maxPriorityFeePerGas=0)
    if to: tx["to"]=to_checksum_address(to)
    req=dict(from_=account.address,data=data,value=hex(value),type="0x2",maxFeePerGas=hex(price),maxPriorityFeePerGas="0x0")
    req["from"]=req.pop("from_")
    if to: req["to"]=tx["to"]
    print("Preparing",ident,tx["chainId"],flush=True)
    tx["gas"]=n(rpc(url,"eth_estimateGas",[req]))
    raw=account.sign_transaction(tx).raw_transaction.hex().removeprefix("0x")
    h=rpc(url,"eth_sendRawTransaction",["0x"+raw])
    r=wait(ident+" receipt",lambda:rpc(url,"eth_getTransactionReceipt",[h]))
    got=rpc(url,"eth_getTransactionByHash",[h])
    gas=n(r["gasUsed"]); paid=n(r["effectiveGasPrice"])
    rec=dict(id=ident,group=group,chainId=tx["chainId"],hash=h,status=n(r["status"]),gasUsed=gas,gasLimit=tx["gas"],effectiveGasPriceWei=str(paid),paidFeeWei=str(gas*paid),maxFeePerGasWei=str(n(got["maxFeePerGas"])),contractAddress=r.get("contractAddress"),gasUsedForL1=r.get("gasUsedForL1"))
    receipts.append(rec);write(ev/"rollout-receipts.json",receipts)
    print(ident,rec["status"],gas,rec["paidFeeWei"],flush=True)
    if is_parent: verify_header(r["blockHash"])
    assert rec["status"]==1 and n(got["type"])==2 and n(got["maxFeePerGas"])==price and n(got["maxPriorityFeePerGas"])==0,ident
    return r
def plan(*args):
    dst=tmp/"plan.json"
    subprocess.run([sys.executable,str(root/"bridge/prepare-mainnet-v13.py"),"--config",str(tmp/"fixture-config.json"),"--tokens-archive",str(tmp/"tokens.zip"),"--pricer-archive",str(tmp/"pricer.zip"),"--activation-rate-wei",cfg["gasToken"]["pricing"]["initialRate"],"--output",str(dst),*args],check=True)
    return read(dst)
def execute(p,ident):
    t=next(t for t in p["transactions"] if t["id"]==ident)
    account=next(a for a in (primary,gov,owner) if a.address.lower()==t["from"].lower())
    if t["chainId"]==42161:
        assert t["type"]=="2" and int(t["maxFeePerGasWei"])==cap
        return send(parent,ident,account,t["to"],t["data"],group="primary" if account==primary else "governance")
    return send(child,ident,account,t["to"],t["data"],group="child")
p=plan()
cyd=execute(p,"cyd")["contractAddress"]
assert call(parent,cyd,"name()",out="string")=="CurveYield"
assert call(parent,cyd,"symbol()",out="string")=="CYD"
assert call(parent,cyd,"decimals()",out="uint8")==18
assert call(parent,cyd,"cap()",out="uint256")==10**27
assert call(parent,cyd,"owner()").lower()==gov.address.lower()
p=plan("--cyd",cyd)
execute(p,"mint")
assert call(parent,cyd,"totalSupply()",out="uint256")==int(d["initialMint"]["amountWei"])
pricer=execute(p,"pricer")["contractAddress"]
assert call(parent,pricer,"owner()").lower()==primary.address.lower()
assert call(parent,pricer,"getExchangeRate()",out="uint256")==int(cfg["gasToken"]["pricing"]["initialRate"])
p=plan("--cyd",cyd,"--pricer",pricer)
for ident in ["pricer-ownership-transfer","factory-cyd-funding","factory-approval"]: execute(p,ident)
assert call(parent,pricer,"owner()").lower()==gov.address.lower()
r=execute(p,"createRollup")
write(ev/"rollup-receipt.json",r)
p=plan("--cyd",cyd,"--pricer",pricer,"--rollup-receipt",str(ev/"rollup-receipt.json"),"--child-deposit-cyd-wei",str(10000*10**18))
dep=p["receiptDerived"];write(ev/"receipt-derived-rollup.json",dep)
assert call(parent,dep["rollup"],"chainId()",out="uint64")==7333
assert call(parent,dep["bridge"],"nativeToken()").lower()==cyd.lower()
assert call(parent,dep["rollup"],"stakeToken()").lower()==cyd.lower()
assert call(parent,dep["sequencerInbox"],"feeTokenPricer()").lower()==pricer.lower()
# Restore the original fixture batch-poster funding, using the distinct governance signer.
def token_balance(account):
    return call(parent,cyd,"balanceOf(address)",["address"],[account],"uint256")
poster_before=token_balance(poster.address)
send(parent,"batch-poster-cyd-funding",gov,cyd,"0x"+(keccak(text="transfer(address,uint256)")[:4]+encode(["address","uint256"],[poster.address,60000*10**18])).hex(),group="governance")
assert token_balance(poster.address)-poster_before==60000*10**18
for ident in ["validator-cyd-funding","child-deposit-funding","child-deposit-approval"]: execute(p,ident)
before_parent=token_balance(primary.address)
before_bridge=token_balance(dep["bridge"])
execute(p,"child-deposit")
assert before_parent-token_balance(primary.address)==10000*10**18
assert token_balance(dep["bridge"])-before_bridge==10000*10**18
verify_delayed_accumulators(dep["bridge"])
node=read(root/"node/mainnet-private-v2.json")
node["chain"]={"id":7333,"info-json":json.dumps(p["chainInfo"])}
node["parent-chain"]["connection"]["url"]=parent
node["http"]["port"]=8649
node["persistent"]={"chain":"/tmp/cy-rehearsal-chain","global-config":"/tmp/cy-rehearsal-global"}
node["node"]["parent-chain-reader"]={"use-finality-data":False}
node["node"]["delayed-sequencer"].update({"use-merge-finality":False,"finalize-distance":0})
node["node"]["batch-poster"].update({"enable":True,"max-delay":"5s","poll-interval":"1s","parent-chain-wallet":{"private-key":poster.key.hex().removeprefix("0x")}})
node["node"]["staker"]["enable"]=False
node["execution"]["forwarding-target"]="null"
# Local read-only RPC headroom for native-token poster gas before fee activation.
# The accepted executable, consensus gas limits and transaction fee caps are unchanged.
node["execution"]["rpc"]["gas-cap"]=1_000_000_000
nodefile=tmp/"node.private.json";write(nodefile,node);nodefile.chmod(0o644)
fix=cfg["infrastructure"]["hosting"]["productionRuntime"]["validatorGenesisFix"]
binary=tmp/"nitro-genesis-fixed"
assert hashlib.sha256(binary.read_bytes()).hexdigest()==fix["artifact"]["binarySha256"]
binary.chmod(0o755)
subprocess.run(["docker","run","-d","--name","curveyield-live-fork-child","--network","host","--no-healthcheck","--mount",f"type=bind,source={binary},target=/usr/local/bin/nitro,readonly","--mount",f"type=bind,source={nodefile},target=/tmp/node.json,readonly","--entrypoint","/usr/local/bin/nitro",fix["runtimeBase"],"--conf.file=/tmp/node.json","--validation.wasm.allowed-wasm-module-roots","/home/user/nitro-legacy/machines,/home/user/target/machines"],check=True)
def ready():
    if subprocess.check_output(["docker","inspect","--format","{{.State.Running}}","curveyield-live-fork-child"],text=True).strip()!="true": raise SystemExit("Child Nitro exited")
    return n(rpc(child,"eth_chainId"))==7333
wait("child RPC",ready,240)
def native_credit():
    if subprocess.check_output(["docker","inspect","--format","{{.State.Running}}","curveyield-live-fork-child"],text=True).strip()!="true":
        raise SystemExit("Child Nitro exited before native credit; inspect preserved runtime log")
    return balance(child,primary.address)==10000*10**18
wait("native CYD deposit credit",native_credit,240)
write(ev/"child-genesis.json",rpc(child,"eth_getBlockByNumber",["0x0",False]))
# Invoke the original full bridge runner with only the necessary live-fork
# endpoint, signer-role and fee-field adaptations. No second implementation.
account_file=tmp/"deployment-account.private.json"
write(account_file,{"address":primary.address,"key":primary.key.hex().removeprefix("0x"),"childOwnerKey":owner.key.hex().removeprefix("0x"),"parentStart":n(fork["number"]),"governance":gov.address,"operator":poster.address})
account_file.chmod(0o600)
write(ev/"cyd-local-genesis.json",{"rollup":dep["rollup"],"bridge":dep["bridge"],"inbox":dep["inbox"],"nativeToken":cyd,"sequencerInbox":dep["sequencerInbox"],"parentChainId":42161,"childChainId":7333})
# Use the same retained wrapper bytecode already selected by the production plan.
wrap=next(t for t in p["transactions"] if t["id"]=="wrapped-native")
with zipfile.ZipFile(tmp/"tokens.zip") as z:
    matches=[]
    for name in z.namelist():
        if name.endswith("/WETH9.json"):
            a=json.loads(z.read(name))
            b=a.get("bytecode",{})
            b=b.get("object") if isinstance(b,dict) else b
            if b and ("0x"+b.removeprefix("0x")).lower()==wrap["data"].lower():
                matches.append(a)
    assert matches,"Accepted WETH9 artifact not found"
    a=matches[0]
    a["bytecode"]={"object":wrap["data"]}
    write(tmp/"wCYD-artifact.json",a)
env=os.environ.copy()
env.update(CYD_LIVE_FORK="1",CYD_EVIDENCE=str(ev),CYD_LOCAL_DIR=str(tmp),YBB_EVIDENCE=str(ev),YBB_FORK_BLOCK=str(n(fork["number"])),WCYD_ARTIFACT=str(tmp/"wCYD-artifact.json"),PARENT_WETH_OVERRIDE="0x82aF49447D8a07e3bd95BD0d56f35241523fBab1")
subprocess.run(["node",str(root/"bridge/deploy-direct-ybb-v9.js"),"--nitro"],cwd=tmp/"bridge-artifacts",env=env,check=True)
