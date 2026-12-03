#!/usr/bin/env python3
"""Independently compile Solidity on GitHub Actions and compare canonical CurveYield creation/runtime."""
import hashlib,io,json,os,pathlib,re,subprocess,tempfile,urllib.request,zipfile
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
    need(inp.get("language") in ("Solidity","Yul") and isinstance(inp.get("sources"),dict),"Solidity or Yul standard JSON required")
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
    if inp["language"]=="Solidity":
        settings["outputSelection"]={"*":{"*":["abi","metadata","evm.bytecode.object","evm.deployedBytecode.object","evm.deployedBytecode.immutableReferences"]}}
    else:
        settings["outputSelection"]={"*":{"*":["evm.bytecode.object","evm.deployedBytecode.object"]}}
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
    # Reverify a replayed deployment using the exact previously accepted
    # compiler input, transaction hash and constructor arguments. Do not
    # depend on stale scanner indexing or the former runtime hash.
    retained=None
    child=None
    if request.get("parentRecord"):
        parent=request["parentRecord"].lower()
        need(ADDR.fullmatch(parent) is not None,"Invalid parent")
        parent_record=json.loads((ROOT/"verified"/(parent+".json")).read_text())
        need(parent_record.get("address")==parent and parent_record.get("chainId")==7333 and parent_record.get("status") in ("exact_creation_and_runtime","exact_creation_runtime_immutables_normalized"),"Parent compiler record invalid")
        known=read(SCAN+"contracts/"+address)["contract"]
        need(known["status"] in ("verified_factory_child","verified_constructor_child") and known["parent"]==parent,"Child deployment evidence not established")
        parent_receipt=rpc("eth_getTransactionReceipt",parent_record["transactionHash"])
        need(parent_receipt and parent_receipt["status"]=="0x1" and parent_receipt["blockHash"]==parent_record["blockHash"] and rpc("eth_getBlockByNumber",parent_receipt["blockNumber"],False)["hash"]==parent_record["blockHash"] and sha(rpc("eth_getCode",parent,"latest").lower())==parent_record["runtimeSha256"],"Parent record no longer canonical")
        child={"parent":parent,"kind":known["status"]}
        build={"input":parent_record["input"],"version":parent_record["version"],"target":request["target"]}
    elif request.get("retainedRecord"):
        retained=json.loads((ROOT/"verified"/(address+".json")).read_text())
        need(retained.get("schema")==1 and retained.get("chainId")==7333 and retained.get("address")==address and retained.get("status") in ("exact_creation_and_runtime","exact_creation_runtime_immutables_normalized"),"Invalid retained compiler record")
        request=dict(request,input=retained["input"],version=retained["version"],target=retained["target"],transactionHash=retained["transactionHash"])
        build=request
    elif request.get("buildArtifact"):
        # Retrieve the exact historical compiler input from the accepted Actions archive.
        artifact=request["buildArtifact"]
        artifact_id=artifact["id"];expected=artifact["sha256"];member=artifact["member"]
        need(isinstance(artifact_id,int) and artifact_id>0 and re.fullmatch(r"[0-9a-f]{64}",expected),"Invalid artifact identity")
        need(isinstance(member,str) and member.endswith(".json") and "/build-info/" in member,"Invalid build-info member")
        archives=cache.setdefault("buildArchives",{})
        if artifact_id not in archives:
            raw=subprocess.check_output(["gh","api","repos/"+os.environ["GITHUB_REPOSITORY"]+"/actions/artifacts/"+str(artifact_id)+"/zip"],timeout=120)
            need(hashlib.sha256(raw).hexdigest()==expected,"Original compiler artifact digest mismatch")
            archives[artifact_id]=raw
        raw=archives[artifact_id]
        need(hashlib.sha256(raw).hexdigest()==expected,"Original compiler artifact digest mismatch")
        with zipfile.ZipFile(io.BytesIO(raw)) as archive:
            info=archive.getinfo(member)
            need(info.file_size<=50000000,"Build-info too large")
            original=json.loads(archive.read(info))
        version=request["version"]
        need(original["solcLongVersion"] in (version,version.split("+")[0]),"Original compiler version differs")
        # Foundry build-info also includes CLI-only path and version fields.
        standard={k:original["input"][k] for k in ("language","sources","settings")}
        build={"input":standard,"version":version,"target":request["target"]}
    elif "input" not in request:
        known=read(SCAN+"contracts/"+address)["contract"]
        need(known["status"] in ("retained_compiler_artifact","verified_reference_creation"),"Canonical retained deployment evidence not established")
        build=read(SCAN+"build/"+address)
    else:
        build=request
        try:
            candidate=read(SCAN+"contracts/"+address)["contract"]
            if candidate["status"] in ("retained_compiler_artifact","verified_reference_creation","upstream_runtime_match","executable_match_metadata_differs"):known=candidate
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
    if retained and retained["blockHash"]==block["hash"] and retained["blockNumber"]==receipt["blockNumber"] and retained["runtimeSha256"]==sha(current.lower()):
        return retained
    historical_checked=True
    try: historical=rpc("eth_getCode",address,receipt["blockNumber"])
    except ValueError as e:
        if not (known or retained or request.get("buildArtifact")) or "missing trie node" not in str(e):raise
        historical_checked=False
        historical=None
    if historical_checked:need(current.lower()==historical.lower(),"Runtime changed since deployment")
    output,compiler_hash=compile_input(version,inp,cache)
    contract=output["contracts"][path][name]
    init=hexcode(contract["evm"]["bytecode"]["object"])
    deployed=contract["evm"].get("deployedBytecode",{})
    runtime=hexcode(deployed.get("object",""))
    if inp["language"]=="Yul" and not runtime:
        # Both original 0.5.8 Yul proxies use this exact 14-byte
        # constant-length CODECOPY/RETURN wrapper. Check the entire
        # compiled creation input before accepting its returned code.
        need(init.startswith("60") and init[4:28]=="80600e600039806000f350fe","Unsupported Yul deployment wrapper")
        n=int(init[2:4],16);runtime=init[28:];need(len(runtime)==2*n,"Yul runtime length differs")
    need(init and runtime,"Empty compiler bytecode")
    actual=tx["input"].lower().removeprefix("0x")
    if child:
        parent=child["parent"]
        if child["kind"]=="verified_factory_child":
            need(tx.get("to","").lower()==parent,"Factory call differs")
            # SafeProxyFactory's canonical ProxyCreation log identifies the child and singleton.
            topic="0x"+"0"*24+address[2:]
            logs=[l for l in receipt["logs"] if l["address"].lower()==parent and topic in [t.lower() for t in l["topics"]]]
            need(len(logs)==1,"Unique canonical proxy creation event required")
            singleton=logs[0]["data"].lower().removeprefix("0x")
            need(len(singleton)==64 and singleton[:24]=="0"*24,"Unexpected proxy constructor argument")
            need(rpc("eth_getStorageAt",address,"0x0","latest").lower().removeprefix("0x")==singleton,"Safe singleton differs")
            # Child initcode must be embedded in the already verified factory runtime.
            need(init in rpc("eth_getCode",parent,"latest").lower(),"Compiled proxy creation code not embedded in factory")
            actual=init+singleton
        else:
            need((receipt.get("contractAddress") or "").lower()==parent and known.get("createNonce")==1,"Parent constructor receipt differs")
            need(init in actual,"Compiled helper creation code not embedded in parent creation")
            child["createNonce"]=1
            actual=init
    elif tx.get("to") is None:
        need((receipt.get("contractAddress") or "").lower()==address,"Creation receipt address mismatch")
    else:
        need(tx["to"].lower()=="0x4e59b44847b379578588920ca78fbf26c0b4956c" and ((known and known["status"]=="verified_reference_creation") or retained),"Only direct creation or known canonical deterministic deployment supported")
        if retained:
            # CREATE2 binds the exact salt and initcode to the destination.
            # The original signed hash is unchanged; verify deployed runtime below.
            need(txhash.lower()==retained["transactionHash"].lower(),"Retained factory transaction differs")
        else:need(known["creationSha256"]==sha(tx["input"].lower()),"Factory input evidence mismatch")
        actual=actual[64:]
    need(actual.startswith(init),"Compiled creation bytecode mismatch: compiled "+str(len(init)//2)+" bytes; actual "+str(len(actual)//2)+" bytes; first differing byte "+str(next((i//2 for i,(a,b) in enumerate(zip(init,actual)) if a!=b),min(len(init),len(actual))//2)))
    args=actual[len(init):]
    expected=(retained or known or {}).get("constructorArguments")
    if expected is not None:need(args==expected.removeprefix("0x").lower(),"Constructor arguments mismatch")
    live=hexcode(current.removeprefix("0x"))
    refs=[r for a in deployed.get("immutableReferences",{}).values() for r in a]
    need(len(live)==len(runtime),"Runtime length mismatch")
    masked=runtime;observed=live
    for r in refs:
        start=2*r["start"];length=2*r["length"]
        need(0<=start<=len(runtime)-length and length>0,"Invalid immutable reference")
        masked=masked[:start]+"0"*length+masked[start+length:]
        observed=observed[:start]+"0"*length+observed[start+length:]
    need(masked==observed,"Compiled runtime mismatch outside declared immutable locations")
    need(rpc("eth_getBlockByNumber",receipt["blockNumber"],False)["hash"]==block["hash"] and rpc("eth_getCode",address,"latest").lower()==current.lower(),"Canonical state changed while compiling")
    return {"schema":1,"chainId":7333,"address":address,"status":"exact_creation_and_runtime" if live==runtime else "exact_creation_runtime_immutables_normalized","version":version,"target":target,"compilerSha256":compiler_hash,"transactionHash":txhash,"blockNumber":receipt["blockNumber"],"blockHash":block["hash"],"runtimeSha256":sha(current.lower()),"creationBytecodeSha256":sha("0x"+init),"constructorArguments":args,"immutableRanges":refs,"historicalRuntimeChecked":historical_checked,"input":inp,"abi":contract.get("abi",[]),"metadata":json.loads(contract["metadata"]) if "metadata" in contract else None,"runId":os.environ["GITHUB_RUN_ID"],"sourceCommit":os.environ["GITHUB_SHA"],**({"childDeployment":child} if child else {})}
def main():
    req=os.environ.get("VERIFY_REQUEST","scan/verification-requests/initial-v1.json")
    need(re.fullmatch(r"scan/verification-requests/[a-zA-Z0-9_-]+\.json",req) is not None,"Invalid request path")
    request=json.loads(pathlib.Path(req).read_text())
    jobs=request.get("contracts",[request]);need(1<=len(jobs)<=40 or (40<len(jobs)<=100 and all(j.get("retainedRecord") for j in jobs)),"Invalid batch size")
    need(int(rpc("eth_chainId"),16)==7333,"Wrong RPC chain")
    results=ROOT/"verified";results.mkdir(exist_ok=True)
    report=[]
    # Optional recovery audit of the actual canonical chain, not a new test.
    # Compare every sender nonce with successful receipts in canonical blocks.
    if request.get("recovery"):
        audit=request["recovery"];first=int(audit["firstBlock"]);head=int(rpc("eth_blockNumber"),16)
        sender=audit["sender"].lower();owner=audit["owner"].lower()
        seen={};owner_rows=[]
        for height in range(first,head+1):
            block=rpc("eth_getBlockByNumber",hex(height),True)
            need(block and int(block["number"],16)==height,"Recovery block unavailable")
            for tx in block["transactions"]:
                who=tx.get("from","").lower()
                if who not in (sender,owner):continue
                r=rpc("eth_getTransactionReceipt",tx["hash"])
                need(r and r["blockHash"]==block["hash"] and r["status"]=="0x1","Recovery receipt failed or not canonical: "+tx["hash"])
                item={"nonce":int(tx["nonce"],16),"hash":tx["hash"],"to":tx.get("to"),"valueWei":str(int(tx["value"],16)),"gasUsed":int(r["gasUsed"],16),"feeWei":str(int(r["gasUsed"],16)*int(r["effectiveGasPrice"],16)),"created":r.get("contractAddress"),"block":height}
                if who==sender:
                    need(item["nonce"] not in seen,"Duplicate Hub nonce")
                    seen[item["nonce"]]=item
                else:owner_rows.append(item)
        need(set(seen)==set(range(int(audit["firstNonce"]),int(audit["endNonce"]))),"Recovered Hub nonce range differs")
        need(seen[int(audit["firstNonce"])]["valueWei"]=="400000000000000000" and seen[int(audit["firstNonce"])]["to"].lower()==owner,"Owner funding differs")
        print("RECOVERY_CANONICAL "+json.dumps({"hubReceipts":len(seen),"ownerReceipts":len(owner_rows),"ownerFunding":seen[int(audit["firstNonce"])],"hubFeesWei":str(sum(int(x["feeWei"]) for x in seen.values())),"ownerFeesWei":str(sum(int(x["feeWei"]) for x in owner_rows)),"ownerTransactions":owner_rows,"created":[x["created"] for x in seen.values() if x["created"]],"head":head}),flush=True)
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
