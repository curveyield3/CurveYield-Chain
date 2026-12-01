#!/usr/bin/env python3
"""Independently compile Solidity on GitHub Actions and compare canonical CurveYield creation/runtime."""
import hashlib,json,os,pathlib,re,subprocess,tempfile,urllib.request
ROOT=pathlib.Path(__file__).resolve().parent
RPC="https://rpc.curveyield.org/"
SCAN="https://scan.curveyield.org/api/index/"
BIN="https://binaries.soliditylang.org/linux-amd64/"
ADDR=re.compile(r"0x[0-9a-f]{40}")
VERSION=re.compile(r"v?0\.\d+\.\d+\+commit\.[0-9a-f]{8}")
def need(ok,msg):
    if not ok: raise ValueError(msg)
def get(url,body=None,limit=5000000):
    req=urllib.request.Request(url,data=body,headers={"User-Agent":"CurveYield-Scan-Verifier/1","Content-Type":"application/json"})
    with urllib.request.urlopen(req,timeout=60) as r:
        b=r.read(limit+1)
    need(len(b)<=limit,"Response too large")
    return b
def read(url):return json.loads(get(url))
def rpc(method,*params):
    j=json.loads(get(RPC,json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params}).encode()))
    need("result" in j,str(j.get("error","RPC result missing")))
    return j["result"]
def sha(x):return hashlib.sha256(x.encode()).hexdigest()
def hexcode(x):
    need(isinstance(x,str) and re.fullmatch(r"(?:[a-fA-F0-9]{2})*",x) is not None,"Unlinked or invalid compiler bytecode")
    return x.lower()
def compile_input(version,inp,cache):
    need(VERSION.fullmatch(version) is not None,"Exact release compiler required")
    version=version.removeprefix("v")
    need(inp.get("language")=="Solidity" and isinstance(inp.get("sources"),dict),"Solidity standard JSON required")
    need(0<len(inp["sources"])<=400 and all(isinstance(v.get("content"),str) for v in inp["sources"].values()),"Every source must have literal content")
    need(len(json.dumps(inp).encode())<=1500000,"Input exceeds 1.5 MB")
    build=next((b for b in cache["manifest"]["builds"] if b["longVersion"]==version and not b.get("prerelease")),None)
    need(build is not None,"Compiler release not found")
    binary=cache["dir"]/build["path"]
    if not binary.exists():
        raw=get(BIN+build["path"],limit=30000000)
        need(hashlib.sha256(raw).hexdigest()==build["sha256"].removeprefix("0x"),"Official compiler SHA-256 mismatch")
        binary.write_bytes(raw);binary.chmod(0o555)
    settings=dict(inp.get("settings",{}))
    settings["outputSelection"]={"*":{"*":["abi","metadata","evm.bytecode.object","evm.deployedBytecode.object","evm.deployedBytecode.immutableReferences"]}}
    payload=dict(inp,settings=settings)
    cache_key=hashlib.sha256(json.dumps([version,payload],sort_keys=True).encode()).hexdigest()
    if cache_key in cache.setdefault("outputs",{}):return cache["outputs"][cache_key],build["sha256"]
    cmd=["docker","run","--rm","-i","--network","none","--read-only","--cap-drop","ALL","--security-opt","no-new-privileges","--memory","2g","--cpus","2","--pids-limit","64","--user","65534:65534","-v",str(binary)+":/solc:ro","ubuntu:22.04","/solc","--standard-json"]
    p=subprocess.run(cmd,input=json.dumps(payload).encode(),stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=600)
    need(p.returncode==0,"Compiler exit "+str(p.returncode)+": "+p.stderr.decode(errors="replace")[:500])
    out=json.loads(p.stdout)
    errors=[e.get("formattedMessage",e.get("message","")) for e in out.get("errors",[]) if e.get("severity")=="error"]
    need(not errors,"; ".join(errors)[:1000])
    cache["outputs"][cache_key]=out
    return out,build["sha256"]
def verify(request,cache):
    address=request["address"].lower();need(ADDR.fullmatch(address) is not None,"Invalid address")
    known=None
    if "input" not in request:
        known=read(SCAN+"contracts/"+address)["contract"]
        need(known["status"] in ("retained_compiler_artifact","verified_reference_creation"),"Canonical retained deployment evidence not established")
        build=read(SCAN+"build/"+address)
    else:
        build=request
        try:
            candidate=read(SCAN+"contracts/"+address)["contract"]
            if candidate["status"] in ("retained_compiler_artifact","verified_reference_creation"):known=candidate
        except Exception:pass
    inp,version,target=build["input"],build["version"],build["target"]
    path,name=target.rsplit(":",1)
    need(path in inp["sources"],"Selected source not in input")
    txhash=request.get("transactionHash") or (known or {}).get("deploymentTransaction")
    need(isinstance(txhash,str) and re.fullmatch(r"0x[a-fA-F0-9]{64}",txhash),"Creation transaction hash required")
    tx=rpc("eth_getTransactionByHash",txhash);receipt=rpc("eth_getTransactionReceipt",txhash)
    need(tx and receipt and receipt["status"]=="0x1" and tx["hash"].lower()==txhash.lower(),"Successful creation receipt required")
    block=rpc("eth_getBlockByNumber",receipt["blockNumber"],False)
    need(block and block["hash"]==receipt["blockHash"]==tx["blockHash"],"Creation block not canonical")
    current=rpc("eth_getCode",address,"latest")
    need(current!="0x","Runtime unavailable")
    if known:need(sha(current.lower())==known["runtimeSha256"],"Scanner runtime evidence changed")
    historical_checked=True
    try: historical=rpc("eth_getCode",address,receipt["blockNumber"])
    except ValueError as e:
        if not known or "missing trie node" not in str(e):raise
        historical_checked=False
        historical=None
    if historical_checked:need(current.lower()==historical.lower(),"Runtime changed since deployment")
    output,compiler_hash=compile_input(version,inp,cache)
    contract=output["contracts"][path][name]
    init=hexcode(contract["evm"]["bytecode"]["object"])
    runtime=hexcode(contract["evm"]["deployedBytecode"]["object"])
    need(init and runtime,"Empty compiler bytecode")
    actual=tx["input"].lower().removeprefix("0x")
    if tx.get("to") is None:
        need((receipt.get("contractAddress") or "").lower()==address,"Creation receipt address mismatch")
    else:
        need(known and tx["to"].lower()=="0x4e59b44847b379578588920ca78fbf26c0b4956c" and known["status"]=="verified_reference_creation","Only direct creation or known canonical deterministic deployment supported")
        need(known["creationSha256"]==sha(tx["input"].lower()),"Factory input evidence mismatch")
        actual=actual[64:]
    need(actual.startswith(init),"Compiled creation bytecode mismatch: compiled "+str(len(init)//2)+" bytes; actual "+str(len(actual)//2)+" bytes; first differing byte "+str(next((i//2 for i,(a,b) in enumerate(zip(init,actual)) if a!=b),min(len(init),len(actual))//2)))
    args=actual[len(init):]
    expected=(known or {}).get("constructorArguments")
    if expected is not None:need(args==expected.removeprefix("0x").lower(),"Constructor arguments mismatch")
    live=hexcode(current.removeprefix("0x"))
    refs=[r for a in contract["evm"]["deployedBytecode"].get("immutableReferences",{}).values() for r in a]
    need(len(live)==len(runtime),"Runtime length mismatch")
    masked=runtime;observed=live
    for r in refs:
        start=2*r["start"];length=2*r["length"]
        need(0<=start<=len(runtime)-length and length>0,"Invalid immutable reference")
        masked=masked[:start]+"0"*length+masked[start+length:]
        observed=observed[:start]+"0"*length+observed[start+length:]
    need(masked==observed,"Compiled runtime mismatch outside declared immutable locations")
    need(rpc("eth_getBlockByNumber",receipt["blockNumber"],False)["hash"]==block["hash"] and rpc("eth_getCode",address,"latest").lower()==current.lower(),"Canonical state changed while compiling")
    return {"schema":1,"chainId":7333,"address":address,"status":"exact_creation_and_runtime" if live==runtime else "exact_creation_runtime_immutables_normalized","version":version,"target":target,"compilerSha256":compiler_hash,"transactionHash":txhash,"blockNumber":receipt["blockNumber"],"blockHash":block["hash"],"runtimeSha256":sha(current.lower()),"creationBytecodeSha256":sha("0x"+init),"constructorArguments":args,"immutableRanges":refs,"historicalRuntimeChecked":historical_checked,"input":inp,"abi":contract["abi"],"metadata":json.loads(contract["metadata"]),"runId":os.environ["GITHUB_RUN_ID"],"sourceCommit":os.environ["GITHUB_SHA"]}
def main():
    req=os.environ.get("VERIFY_REQUEST","scan/verification-requests/initial-v1.json")
    need(re.fullmatch(r"scan/verification-requests/[a-zA-Z0-9_-]+\.json",req) is not None,"Invalid request path")
    request=json.loads(pathlib.Path(req).read_text())
    jobs=request.get("contracts",[request]);need(1<=len(jobs)<=40,"Invalid batch size")
    need(int(rpc("eth_chainId"),16)==7333,"Wrong RPC chain")
    results=ROOT/"verified";results.mkdir(exist_ok=True)
    report=[]
    with tempfile.TemporaryDirectory() as d:
        cache={"dir":pathlib.Path(d),"manifest":read(BIN+"list.json")}
        for j in jobs:
            try:
                record=verify(j,cache)
                path=results/(record["address"]+".json")
                path.write_text(json.dumps(record,separators=(",",":"),ensure_ascii=False)+"\n")
                report.append({"address":record["address"],"status":record["status"]})
            except Exception as e:
                report.append({"address":j.get("address"),"status":"not_verified","reason":str(e)[:1200]})
            print(json.dumps(report[-1]),flush=True)
    pathlib.Path("scan-verification-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print("Accepted",sum(x["status"]!="not_verified" for x in report),"of",len(report),flush=True)
if __name__=="__main__":main()
