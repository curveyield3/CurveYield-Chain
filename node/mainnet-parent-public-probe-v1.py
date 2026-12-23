#!/usr/bin/env python3
"""Bounded public parent RPC read compatibility, no keys or transactions."""
import concurrent.futures,json,pathlib,time,urllib.request,urllib.error,re
from eth_utils import keccak
PROVIDERS={
 "official":"https://arb1.arbitrum.io/rpc",
 "publicnode":"https://arbitrum-one-rpc.publicnode.com",
 "drpc-public":"https://arbitrum.drpc.org",
 "1rpc":"https://public.1rpc.io/arb",
 "llama":"https://arbitrum.llamarpc.com",
 "blockpi-public":"https://arbitrum.blockpi.network/v1/rpc/public",
 "blockreq":"https://arbitrum-one-rpc.blockreq.com/v1/rpc/public",
 "tenderly":"https://arbitrum.gateway.tenderly.co",
 "ankr":"https://rpc.ankr.com/arbitrum",
}
INBOX="0xD5Ad6Ca18c956772BF98D20B46D662D0B410D765"
BRIDGE="0xC1066F2Cd8D340456450224c5D46921b3FbE3CAd"
def diagnostic(response):
    e=response.get("error") or {}; m=str(e.get("message","")).lower()
    tags=("revert","archive","historical","missing trie","rate limit","invalid argument","invalid params","unsupported","timeout","unauthorized","forbidden","unavailable","header not found")
    return {"code":e.get("code"),"category":next((t for t in tags if t in m),"other")}
def probe(item):
    name,url=item
    def q(method,params):
        body=json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params}).encode()
        try:
            req=urllib.request.Request(url,data=body,headers={"Content-Type":"application/json","Accept":"application/json","User-Agent":"CurveYield-ReadOnlyReadiness/1.0"})
            with urllib.request.urlopen(req,timeout=8) as res:
                obj=json.loads(res.read(1_000_000))
            if "result" in obj:return obj["result"],None
            return None,diagnostic(obj)
        except urllib.error.HTTPError as e:return None,{"http":e.code}
        except (OSError,ValueError,TypeError) as e:return None,{"category":type(e).__name__}
    def count(to,sig,block):
        v,e=q("eth_call",[{"to":to,"data":"0x"+keccak(text=sig)[:4].hex()},block])
        if not isinstance(v,str) or not re.fullmatch(r"0x[0-9a-fA-F]{64}",v):
            return {"count":None,"error":e or {"category":"malformed"}}
        return {"count":int(v,16),"error":None}
    network,error=q("eth_chainId",[])
    result={"provider":name,"chainIdOK":network=="0xa4b1","chainError":error}
    if network!="0xa4b1":return result
    for label,to,sig,block in [
        ("latestBatch",INBOX,"batchCount()","latest"),
        ("latestDelayed",BRIDGE,"delayedMessageCount()","latest"),
        ("publishedBatch",INBOX,"batchCount()",hex(535880623)),
        ("observedBatch",INBOX,"batchCount()",hex(535887787))]:
        time.sleep(1.05)
        result[label]=count(to,sig,block)
        # Never keep probing a provider that rejects access or throttles us.
        e=result[label]["error"] or {}
        if e.get("http") in (401,403,429) or e.get("category")=="rate limit":break
    return result
def main():
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:
        results=list(ex.map(probe,PROVIDERS.items()))
    for result in results:print(json.dumps(result),flush=True)
    good=[x["provider"] for x in results if x.get("latestBatch",{}).get("count",0) and x.get("latestBatch",{}).get("count")>=28 and x.get("latestDelayed",{}).get("count") is not None and x.get("publishedBatch",{}).get("count")==28 and x.get("observedBatch",{}).get("count")==28]
    summary={"verifiedReadProviders":good,"tested":len(results),"results":results}
    path=pathlib.Path("evidence");path.mkdir(exist_ok=True)
    (path/"public-parent-probe.json").write_text(json.dumps(summary,indent=2)+"\n")
    print("VERIFIED_READ_PROVIDERS",json.dumps(good),flush=True)
if __name__=="__main__":main()
