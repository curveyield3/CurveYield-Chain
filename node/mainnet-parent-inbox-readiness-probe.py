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
    for height in [535880622,535880623,535887787,"latest"]:
        block=hex(height) if isinstance(height,int) else height
        entry={"height":height}
        for label,to,sig in [
            ("batchCount",inbox,"batchCount()"),
            ("delayedMessageCount",bridge,"delayedMessageCount()")]:
            value,err=call(to,sig,block)
            entry[label]={"count":value,"error":err}
        for label,to,sig,count_key in [
            ("batchAccumulator",inbox,"inboxAccs(uint256)","batchCount"),
            ("delayedAccumulator",bridge,"delayedInboxAccs(uint256)","delayedMessageCount")]:
            count=entry[count_key]["count"]
            if count:
                value,err=call(to,sig,block,count-1)
                entry[label]={"available":value is not None,"error":err}
        report.append(entry)
        print(json.dumps(entry),flush=True)
    path=pathlib.Path("evidence");path.mkdir(exist_ok=True)
    (path/"parent-inbox-readiness.json").write_text(json.dumps(report,indent=2)+"\n")
    assert all(e["batchCount"]["count"] is not None and e["delayedMessageCount"]["count"] is not None for e in report)
    assert report[0]["batchCount"]["count"]==27
    assert report[1]["batchCount"]["count"]>=28 and report[2]["batchCount"]["count"]>=28
    assert all(all(e[k]["available"] for k in ("batchAccumulator","delayedAccumulator") if k in e) for e in report)
    print("Exact pre/post publication parent inbox reads passed; no write RPC.",flush=True)
if __name__=="__main__":main()
