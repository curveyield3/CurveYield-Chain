#!/usr/bin/env python3
"""Read-only raw runtime comparison against the published v3.2.0 package.
No Solidity compilation, test, signing or broadcast. Report mismatches honestly.
"""
import json, pathlib, sys, tarfile, time, urllib.request
from eth_utils import keccak
from eth_abi import decode
C=json.loads(pathlib.Path("bridge/config-v74.json").read_text())
F=C["mainnet"]["deploymentPreparation"]["pinnedFactory"]
U="https://arb1.arbitrum.io/rpc"
FALLBACK="https://arbitrum-one-rpc.publicnode.com"
def rpc(method,params):
    for url in (U,FALLBACK):
        for attempt in range(3):
            try:
                req=urllib.request.Request(url,data=json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params}).encode(),headers={"Content-Type":"application/json"})
                with urllib.request.urlopen(req,timeout=20) as r: result=json.load(r)
                if "result" not in result: raise RuntimeError(str(result.get("error")))
                return result["result"]
            except (OSError,RuntimeError,ValueError):
                if attempt<2: time.sleep(2**attempt)
    raise RuntimeError("Parent RPC read failed: "+method)
def call(to,sig,outputs):
    v=rpc("eth_call",[{"to":to,"data":"0x"+keccak(text=sig)[:4].hex()},"latest"])
    return decode(outputs,bytes.fromhex(v[2:]))
assert int(rpc("eth_chainId",[]),16)==42161
rows=[("factory",F["address"],"RollupCreator")]
names={"rollupAdminLogic":"RollupAdminLogic","rollupUserLogic":"RollupUserLogic","bridgeCreator":"BridgeCreator","osp":"OneStepProofEntry","challengeManagerTemplate":"EdgeChallengeManager","upgradeExecutorLogic":"UpgradeExecutor","validatorWalletCreator":"ValidatorWalletCreator","l2FactoriesDeployer":"DeployHelper"}
for key,name in names.items():
    (actual,)=call(F["address"],key+"()",["address"])
    if actual.lower()!=F["templates"][key].lower(): raise RuntimeError("Live template changed: "+key)
    rows.append((key,actual,name))
for selector,contracts in (("ethBasedTemplates",["Bridge","SequencerInbox","SequencerInbox","Inbox","RollupEventInbox","Outbox"]),("erc20BasedTemplates",["ERC20Bridge","SequencerInbox","SequencerInbox","ERC20Inbox","ERC20RollupEventInbox","ERC20Outbox"])):
    addresses=call(F["templates"]["bridgeCreator"],selector+"()",["address"]*6)
    for i,(address,name) in enumerate(zip(addresses,contracts)): rows.append((selector+":"+str(i),address,name))
with tarfile.open(sys.argv[1],"r:gz") as t:
    index={}
    for member in t.getmembers():
        if member.isfile() and member.name.endswith(".json") and "/build/contracts/" in member.name:
            name=member.name.rsplit("/",1)[-1][:-5]
            index.setdefault(name,[]).append(member)
    results=[]
    for role,address,name in rows:
        code=rpc("eth_getCode",[address,"latest"])
        if not code or code=="0x": raise RuntimeError("No code at "+address)
        actual=bytes.fromhex(code[2:])
        item={"role":role,"address":address,"contract":name,"liveBytes":len(actual),"liveHash":"0x"+keccak(actual).hex()}
        candidates=[]
        for member in index.get(name,[]):
            a=json.load(t.extractfile(member)); b=a.get("deployedBytecode","")
            if isinstance(b,str) and b.startswith("0x"):
                try: candidates.append((member.name,bytes.fromhex(b[2:])))
                except ValueError: pass
        if len(candidates)==1:
            path,expected=candidates[0]
            item.update({"packageArtifact":path,"packageBytes":len(expected),"packageHash":"0x"+keccak(expected).hex(),"exactMatch":expected==actual,"differentByteCount":sum(a!=b for a,b in zip(expected,actual))+abs(len(expected)-len(actual))})
        else: item.update({"exactMatch":None,"reason":"Published package artifact missing or ambiguous","candidates":[p for p,b in candidates]})
        results.append(item)
        print(json.dumps(item),flush=True)
result={"parentChainId":42161,"package":"@arbitrum/nitro-contracts@3.2.0","results":results,"exactMatches":sum(x["exactMatch"] is True for x in results),"mismatches":sum(x["exactMatch"] is False for x in results),"unavailable":sum(x["exactMatch"] is None for x in results),"note":"Exact raw runtime comparison only. Immutable substitutions not masked; nonmatches require analysis."}
pathlib.Path("evidence/factory-bytecode-comparison.json").write_text(json.dumps(result,indent=2)+"\n")
print("Comparison summary",json.dumps({k:v for k,v in result.items() if k!="results"}))
