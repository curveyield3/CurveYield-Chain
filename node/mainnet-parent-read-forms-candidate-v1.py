#!/usr/bin/env python3
"""Read-only targeted native inbox initialization diagnostics. No signer or writes."""
import importlib.util, json, pathlib, os, concurrent.futures
from eth_utils import keccak
HERE=pathlib.Path(__file__).resolve().parent
assert all(not os.environ.get(k) for k in ("NODE_PRODUCTION_SIGNER","MAINNET_VALIDATOR_KEY","MAINNET_TUNNEL_TOKEN"))
spec=importlib.util.spec_from_file_location("parent_router",HERE/"mainnet-parent-rpc-v1.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
router=m.Router()
inbox="0xD5Ad6Ca18c956772BF98D20B46D662D0B410D765"
bridge="0xC1066F2Cd8D340456450224c5D46921b3FbE3CAd"
def query(method,params):
    q={"jsonrpc":"2.0","id":1,"method":method,"params":params}
    try:
        answer=router.submit([q])[0].future.result(timeout=28)
    except concurrent.futures.TimeoutError:
        return None,"timeout"
    if "error" in answer:return None,str(answer["error"].get("code"))
    return answer.get("result"),None
def call(to,sig,block,index=None):
    data="0x"+keccak(text=sig)[:4].hex()+(format(index,"064x") if index is not None else "")
    v,e=query("eth_call",[{"to":to,"data":data},block])
    if e or not isinstance(v,str) or len(v)!=66:
        return None,e or "unexpected_length"
    return int(v,16),None
def main():
    report=[]
    # No signer, no private fallback. Choose a single recent header and use
    # the exact same block on both numeric and EIP-1898 forms.
    head,err=query("eth_getBlockByNumber",["latest",False])
    if err or not isinstance(head,dict): raise SystemExit("Public header unavailable")
    reference=int(head["number"],16)
    forms=[("fixed-checkpoint",hex(535880623)),("near-head",hex(reference)),("near-head-hash",{"blockHash":head["hash"],"requireCanonical":True})]
    for label,block in forms:
        entry={"label":label}
        for name,to,sig in (("batchCount",inbox,"batchCount()"),("delayedMessageCount",bridge,"delayedMessageCount()")):
            value,reason=call(to,sig,block)
            entry[name]={"count":value,"error_code":reason}
        for name,to,sig,ck in (("batchAccumulator",inbox,"inboxAccs(uint256)","batchCount"),("delayedAccumulator",bridge,"delayedInboxAccs(uint256)","delayedMessageCount")):
            count=entry[ck]["count"]
            if count:
                value,reason=call(to,sig,block,count-1)
                entry[name]={"available":value is not None,"error_code":reason}
        report.append(entry)
        print(json.dumps(entry),flush=True)
    path=pathlib.Path("evidence");path.mkdir(exist_ok=True)
    receipt={"read_only":True,"near_head_number":reference,"calls":report,"provider_usage":[p.summary(m.time.monotonic()) for p in router.endpoints]}
    (path/"candidate-parent-read-forms.json").write_text(json.dumps(receipt,indent=2)+"\n")
    print(json.dumps({"provider_usage":receipt["provider_usage"]}),flush=True)
if __name__=="__main__":main()
