#!/usr/bin/env python3
"""Mainnet parent JSON-RPC router; replaces the eRPC process at the same address.

Provider policies:
https://drpc.org/docs/howitworks/ratelimiting
https://drpc.org/docs/pricing/compute-units
https://drpc.org/docs/arbitrum-api
https://docs.blockpi.io/pricing/pricing-and-rate-limit
https://docs.blockpi.io/pricing/request-unit-ru
https://docs.blockpi.io/pricing/request-unit-ru/evm-ru-table
https://docs.blockpi.io/basic-tutorials/best-practices
https://docs.blockpi.io/build/api-reference/arbitrum
"""
import concurrent.futures as cf
import itertools, json, os, re, threading, time, urllib.request, urllib.error
from collections import deque
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# Only documented Arbitrum HTTPS methods with published BlockPI RU prices.
# Archive-mode costs are represented in tenths of an RU: base * 13.
BLOCKPI = {
    "eth_chainId":5,"eth_syncing":5,"net_version":5,"eth_blockNumber":10,
    "eth_getBalance":15,"eth_getCode":15,"eth_getStorageAt":15,
    "eth_getTransactionCount":15,"eth_gasPrice":15,"web3_clientVersion":15,
    "web3_sha3":15,"eth_getTransactionReceipt":15,
    "eth_getBlockTransactionCountByNumber":15,"eth_getBlockTransactionCountByHash":15,
    "eth_getBlockByNumber":20,"eth_getBlockByHash":20,"eth_call":20,
    "eth_estimateGas":20,"eth_getTransactionByBlockHashAndIndex":30,
    "eth_getTransactionByBlockNumberAndIndex":30,"eth_getTransactionByHash":35,
    "eth_getLogs":50,"eth_sendRawTransaction":200,
}
DRPC = set(BLOCKPI) | {
    "eth_accounts","eth_getProof","eth_getBlockReceipts","eth_feeHistory",
    "eth_maxPriorityFeePerGas","eth_createAccessList","eth_protocolVersion",
    "net_listening","net_peerCount","eth_getUncleByBlockHashAndIndex",
    "eth_getUncleByBlockNumberAndIndex","eth_getUncleCountByBlockHash",
    "eth_getUncleCountByBlockNumber","eth_coinbase","eth_mining","eth_hashrate",
}
WRITE = "eth_sendRawTransaction"
ROUTE = "/parent/evm/42161"
# Two overlapping workflow slots share each endpoint's 75% budget.
# BlockPI: 15 calls and 300 RU/s total; dRPC: 18 calls and 360 CU/s total.
SLOT = int(os.environ.get("STAGE","1"))
SERIAL = itertools.count(1)

def reply(request, code, message):
    return {"jsonrpc":"2.0","id":request.get("id"),"error":{"code":code,"message":message}}

def rate_error(response):
    err=response.get("error") or {}
    msg=str(err.get("message","")).lower()
    return err.get("code") in (429,"429") or any(x in msg for x in (
        "rate limit","rate-limit","ratelimit","too many requests","requests per second",
        "request rate exceeded","ru per second","cu per second","rups limit","rps limit"))

def retryable(response):
    err=response.get("error") or {}
    msg=str(err.get("message","")).lower()
    return rate_error(response) or err.get("code") in (-32601,-32603,-32002) or any(x in msg for x in (
        "method not supported","method not available","method disabled","methoddisabled",
        "archive","historical state","missing trie node","missing historical data",
        "block range","blockrange","logsargvlimit","response size","response too large",
        "timeout","timed out","service unavailable","upstream unavailable"))

def size_multiplier(method, size):
    # BlockPI bills a further base-price increment per additional traffic
    # interval. Reserve one extra interval on potentially large results, then
    # account for the observed response size (which cannot be known in advance).
    threshold=200000 if method=="eth_getLogs" else 1000000
    return max(1,(size+threshold-1)//threshold)

class Endpoint:
    def __init__(self,name,url,kind,primary=True):
        self.name,self.url,self.kind,self.primary=name,url,kind,primary
        self.calls,self.units,self.batch=(
            (8 if SLOT==1 else 7,1500,750) if kind=="blockpi" else
            (9,180,2) if kind=="drpc" else (2,2,1))
        self.used=deque()
        self.rate_events=deque()
        self.cool=0
        self.disabled=False
        self.verified=False
        self.busy=False
        self.unsupported=set()

    def price(self,r):
        m=r["method"]
        if m in self.unsupported: return None
        if self.kind=="drpc":
            # The Arbitrum dRPC reference documents the block-number form.
            if m=="eth_getBlockReceipts" and r.get("params") and len(str(r["params"][0]))==66:
                return None
            return 20 if m in DRPC else None
        if self.kind!="blockpi": return 1
        if m not in BLOCKPI: return None
        if m=="eth_getLogs":
            p=(r.get("params") or [{}])[0]
            if not isinstance(p,dict) or "blockHash" in p: return None
            a,b=p.get("fromBlock","latest"),p.get("toBlock","latest")
            if isinstance(a,str) and isinstance(b,str) and a.startswith("0x") and b.startswith("0x"):
                if int(b,16)-int(a,16)+1 > (5000 if p.get("address") else 1024): return None
        base=13*BLOCKPI[m]
        large=m in ("eth_getLogs","eth_getBlockByNumber","eth_getBlockByHash",
                    "eth_getTransactionReceipt","eth_call")
        return base*(2 if large else 1)

    def remaining(self,now):
        while self.used and now-self.used[0][0]>=1: self.used.popleft()
        return self.calls-sum(x[1] for x in self.used),self.units-sum(x[2] for x in self.used)

    def limited(self,now,retry_after):
        while self.rate_events and now-self.rate_events[0]>=120: self.rate_events.popleft()
        self.rate_events.append(now)
        self.cool=now+max(10,retry_after)
        if len(self.rate_events)>=5: self.disabled=True
        print(self.name,"disabled for workflow" if self.disabled else "rate-limited; cooling",
              "events/120s",len(self.rate_events),flush=True)

    def exchange(self,requests):
        body=json.dumps(requests if len(requests)>1 else requests[0],separators=(",",":")).encode()
        req=urllib.request.Request(self.url,data=body,headers={"Content-Type":"application/json"})
        retry_after=0
        try:
            with urllib.request.urlopen(req,timeout=2 if self.kind=="drpc" else 8) as res:
                raw=res.read()
        except urllib.error.HTTPError as e:
            try: retry_after=max(0,float(e.headers.get("Retry-After","0")))
            except (TypeError,ValueError): pass
            if e.code==429:
                return {},True,retry_after
            try: raw=e.read()
            except OSError: return {},False,0
        except (OSError,ValueError): return {},False,0
        try: out=json.loads(raw)
        except (ValueError,UnicodeError): return {},False,0
        if isinstance(out,dict) and "error" in out and out.get("id") is None:
            out=[{**out,"id":r["id"]} for r in requests]
        elif isinstance(out,dict): out=[out]
        if not isinstance(out,list): return {},False,0
        result={x.get("id"):x for x in out if isinstance(x,dict) and ("result" in x or "error" in x)}
        return result,any(rate_error(x) for x in result.values()),retry_after

class Task:
    def __init__(self,request):
        self.original=request
        self.request={**request,"id":next(SERIAL)}
        self.future=cf.Future()
        self.until=time.monotonic()+22
        self.tried=set()
        self.last=None
    def finish(self,response):
        if not self.future.done(): self.future.set_result({**response,"id":self.original.get("id")})

class Router:
    def __init__(self):
        self.endpoints=[]
        seen=set()
        configured=(
            ("drpc",os.environ.get("DRPC_ARBITRUM"),"drpc",True),
            ("blockpi-1",os.environ.get("BLOCKPI_RPC_ARBITRUM"),"blockpi",True),
            ("blockpi-2",os.environ.get("BLOCKPI_RPC_ARBITRUM2"),"blockpi",True),
            ("official","https://arb1.arbitrum.io/rpc","public",True),
            ("blockpi-existing",os.environ.get("BLOCKPI_ARBITRUM_ONE_RPC"),"blockpi",True),
            ("publicnode","https://arbitrum-one-rpc.publicnode.com","public",False),
        )
        for name,url,kind,primary in configured:
            url=(url or "").strip()
            if not url or url in seen: continue
            seen.add(url)
            self.endpoints.append(Endpoint(name,url,kind,primary))
        self.cursor=0
        self.pending=[]
        self.cv=threading.Condition()
        self.pool=cf.ThreadPoolExecutor(max_workers=len(self.endpoints))
        print("Parent RPC slot",SLOT,"endpoints",
              ", ".join(f"{p.name}:{p.calls}/s,batch<={min(p.batch,p.calls)}" for p in self.endpoints),flush=True)
        threading.Thread(target=self.schedule,daemon=True).start()

    def submit(self,requests):
        tasks=[Task(r) for r in requests]
        with self.cv:
            self.pending.extend(tasks)
            self.cv.notify()
        return tasks

    def schedule(self):
        with self.cv:
            while True:
                self.cv.wait_for(lambda:bool(self.pending))
                self.cv.wait(.015) # coalesce concurrent Nitro requests
                now=time.monotonic()
                groups={p:[] for p in self.endpoints}
                keep=[]
                for t in self.pending:
                    if now>=t.until:
                        t.finish(t.last or reply(t.original,-32002,"Parent RPC request deadline exceeded"))
                        continue
                    ordered=self.endpoints[self.cursor:]+self.endpoints[:self.cursor]
                    eligible=[]
                    for p in ordered:
                        if p.disabled or p.name in t.tried: continue
                        cost=p.price(t.request)
                        if cost is None or cost>p.units: continue
                        eligible.append((p,cost))
                    if not eligible:
                        t.finish(t.last or reply(t.original,-32601,"No available provider for parent RPC method"))
                        continue
                    chosen=None
                    for p,cost in sorted(eligible,key=lambda pair:not pair[0].primary):
                        if p.busy or now<p.cool: continue
                        calls,units=p.remaining(now)
                        g=groups[p]
                        if not p.verified:
                            if not g:
                                probe={"jsonrpc":"2.0","id":next(SERIAL),"method":"eth_chainId","params":[]}
                                charge=p.price(probe)
                                if calls>=1 and units>=charge:
                                    p.busy=True
                                    use=[now,1,charge]
                                    p.used.append(use)
                                    self.pool.submit(self.complete,p,[],use,probe)
                            continue
                        if (len(g)>=min(p.batch,calls) or sum(c for _,c in g)+cost>units or
                            (g and (t.request["method"]==WRITE or g[0][0].request["method"]==WRITE))):
                            continue
                        chosen=(p,cost)
                        break
                    if chosen is None:
                        keep.append(t)
                        continue
                    p,cost=chosen
                    groups[p].append((t,cost))
                    self.cursor=(self.endpoints.index(p)+1)%len(self.endpoints)
                self.pending=keep
                for p,g in groups.items():
                    if not g: continue
                    p.busy=True
                    use=[now,len(g),sum(c for _,c in g)]
                    p.used.append(use)
                    self.pool.submit(self.complete,p,g,use,None)
                if self.pending: self.cv.wait(.05)

    def complete(self,p,group,use,probe):
        requests=[probe] if probe else [t.request for t,_ in group]
        try: results,limited,retry_after=p.exchange(requests)
        except Exception: results,limited,retry_after={},False,0
        with self.cv:
            now=time.monotonic()
            # Count the whole in-flight batch against the rolling window until
            # completion; charge any additional observed BlockPI traffic.
            use[0]=now
            if p.kind=="blockpi" and not probe:
                use[2]=sum(max(cost,13*BLOCKPI[t.request["method"]]*size_multiplier(
                    t.request["method"],len(json.dumps(results.get(t.request["id"],{}),separators=(",",":")).encode())))
                    for t,cost in group)
            if limited: p.limited(now,retry_after)
            if probe:
                value=results.get(probe["id"],{}).get("result")
                if value=="0xa4b1":
                    p.verified=True
                    print(p.name,"Arbitrum One ready",flush=True)
                elif value is not None:
                    p.disabled=True
                    print(p.name,"disabled: wrong chain ID",flush=True)
                elif not limited: p.cool=now+2
            for t,_ in group:
                r=results.get(t.request["id"])
                if r is not None and not retryable(r):
                    t.finish(r)
                    continue
                t.last=r or reply(t.original,-32002,"Parent upstream unavailable")
                if r is not None and (r.get("error") or {}).get("code")==-32601:
                    p.unsupported.add(t.request["method"])
                if not limited or (r is not None and not rate_error(r)):
                    t.tried.add(p.name)
                self.pending.append(t)
            p.busy=False
            self.cv.notify_all()

def split_logs(r):
    if r.get("method")!="eth_getLogs": return [r]
    params=r.get("params") or [{}]
    p=params[0]
    if not isinstance(p,dict) or "blockHash" in p: return [r]
    a,b=p.get("fromBlock"),p.get("toBlock")
    if not (isinstance(a,str) and isinstance(b,str) and a.startswith("0x") and b.startswith("0x")): return [r]
    try: lo,hi=int(a,16),int(b,16)
    except ValueError: return [r]
    step=5000 if p.get("address") else 1024
    return [{**r,"params":[{**p,"fromBlock":hex(n),"toBlock":hex(min(hi,n+step-1))},*params[1:]]}
            for n in range(lo,hi+1,step)] if hi-lo+1>step else [r]

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_POST(self):
        if self.path!=ROUTE:
            self.send_error(404); return
        try:
            payload=json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            batch=isinstance(payload,list)
            requests=payload if batch else [payload]
            if not requests or not all(isinstance(r,dict) and isinstance(r.get("method"),str) for r in requests):
                raise ValueError("Invalid RPC request")
            parts=[split_logs(r) for r in requests]
            tasks=self.server.router.submit([r for part in parts for r in part])
            responses=iter(t.future.result(timeout=24) for t in tasks)
            out=[]
            for request,part in zip(requests,parts):
                result=[next(responses) for _ in part]
                if len(result)==1: out.append(result[0])
                else:
                    failure=next((r for r in result if "error" in r),None)
                    out.append(failure if failure else {"jsonrpc":"2.0","id":request.get("id"),
                        "result":[log for r in result for log in r["result"]]})
            body=json.dumps(out if batch else out[0],separators=(",",":")).encode()
        except (ValueError,KeyError,TypeError,cf.TimeoutError):
            body=json.dumps(reply({},-32002,"Parent RPC request failed")).encode()
        self.send_response(200)
        self.send_header("Content-Type","application/json")
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        try: self.wfile.write(body)
        except (BrokenPipeError,ConnectionResetError): pass

if __name__=="__main__":
    server=ThreadingHTTPServer(("127.0.0.1",4000),Handler)
    server.router=Router()
    server.serve_forever()
