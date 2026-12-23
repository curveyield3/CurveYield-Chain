"""Offline tests for observer snapshot selection. No RPC, funds, signing, or network."""
import ast, base64, copy, hashlib, json, re, shutil, tempfile
from pathlib import Path
from types import SimpleNamespace
SRC=Path(__file__).with_name("mainnet-handoff-v3.py")
tree=ast.parse(SRC.read_text())
names={"observer_checkpoint_receipt_valid","bootstrap_latest_snapshot","capture_observer_bootstrap"}
code=compile(ast.Module(body=[x for x in tree.body if isinstance(x,ast.FunctionDef) and x.name in names],type_ignores=[]),str(SRC),"exec")
genesis={"hash":"genesis"}
block={"number":152,"hash":"canonical","stateRoot":"root"}
cp={"block":block,"batch":27,"observedLatest":152,"parentBatchCount":28}
blob=b"synthetic archive only"
manifest={"version":1,"campaign":"100","run":"100","chainId":7333,"parentChainId":42161,"configSha":"source","genesis":genesis,"block":block,"layout":{},"bytes":len(blob),"sha256":hashlib.sha256(blob).hexdigest()}
receipt={"version":1,"kind":"published-readonly-observer","nativeSyncComplete":True,"snapshot":manifest,"checkpoint":cp,"run":"100","configSha":"source","chainId":7333}
artifact={"id":1,"name":"mainnet-observer-snapshot-100","expired":False,"created_at":"1","workflow_run":{"id":100,"head_sha":"source","head_branch":"test"}}
old={**artifact,"name":"mainnet-cycle-snapshot-100"}
def scenario(artifacts,proof=receipt,parent_count=28,steps_ok=True,corrupt=False):
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp); snap=root/"snapshot"; state=root/"state"; state.mkdir()
        calls=[]; downloaded=[]; installed=[]
        def api(*args):
            calls.append(args)
            if "actions/artifacts" in str(args):return {"artifacts":artifacts}
            if "/jobs" in args[0]:
                return {"jobs":[{"name":"mainnet-startup","steps":[{"name":n,"conclusion":"success" if steps_ok else "failure"} for n in ("Verify real deployment and synchronize read-only observer","Preserve qualified published observer checkpoint")]}]}
            if "/contents/" in str(args):
                envelope={"repository":"test/repo","campaign":"100","run":"100","data":proof}
                return {"content":base64.b64encode(json.dumps(envelope).encode()).decode()}
            return {"id":100,"head_sha":"source","head_branch":"test","path":".github/workflows/nitro-testnet-handoff.yml","display_title":"root","status":"in_progress"}
        def download(*a,**kw):
            downloaded.append(True)
            (snap/"manifest.json").write_text(json.dumps(manifest))
            (snap/"qualification.json").write_text(json.dumps(proof))
            (snap/"snapshot.tar.gz").write_bytes(b"bad" if corrupt else blob)
        def install(m,stop_observer):
            assert m==manifest and stop_observer is False
            installed.append(True)
        ns={"d":{"rpcOrigin":{"earlyTransition":{"incumbentGenesis":genesis}}},"h":SimpleNamespace(SNAP=snap,batch_count=lambda:parent_count,file_digest=lambda p:hashlib.sha256(p.read_bytes()).hexdigest(),inspect_archive=lambda *a:None),
            "STATE":state,"REPO":"test/repo","RUN":"new","os":SimpleNamespace(environ={"GITHUB_REF_NAME":"test"}),"heartbeat_stage":lambda *a:None,"bootstrap_api":api,"compatible_snapshot_source":lambda x:True,
            "subprocess":SimpleNamespace(run=download,DEVNULL=None,PIPE=None,SubprocessError=Exception),"install_cycle_snapshot":install,"record":lambda *a:None,"base64":base64,"json":json,"re":re,"shutil":shutil}
        exec(code,ns)
        result=ns["bootstrap_latest_snapshot"]()
        return result,downloaded,installed,calls

assert scenario([old])[:3]==(None,[],[])
assert scenario([artifact],parent_count=29)[:3]==(None,[],[])
assert scenario([artifact],steps_ok=False)[:3]==(None,[],[])
q=copy.deepcopy(receipt);q["nativeSyncComplete"]=False
assert scenario([artifact],proof=q)[:3]==(None,[],[])
q=copy.deepcopy(receipt);q["checkpoint"]["observedLatest"]=153
assert scenario([artifact],proof=q)[:3]==(None,[],[])
q=copy.deepcopy(receipt);q["checkpoint"]["block"]["hash"]="wrong"
# deepcopy preserves aliases between manifest and checkpoint; break the alias deliberately.
q["snapshot"]=manifest
assert scenario([artifact],proof=q)[:3]==(None,[],[])
assert scenario([artifact],corrupt=True)[:3]==(None,[True],[])
result,downloads,installs,_=scenario([artifact,old])
assert result=={"manifest":manifest,"release":{"block":block,"batch":27}} and downloads==[True] and installs==[True]
print("PASS: eight bootstrap selection scenarios, including current active observer, stale batch, unpublished head, bad roots, failed qualification, corrupt archive, old cycle exclusion.")

def capture_case(checkpoint=cp,final_count=28,head=block):
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp);snap=root/"cycle";events=[];records=[]
        def capture():
            events.append("capture");snap.mkdir()
            (snap/"manifest.json").write_text(json.dumps(manifest))
            (snap/"snapshot.tar.gz").write_bytes(blob)
            return {**manifest,"block":head}
        def runtime(active):
            assert not active
            events.append("observer")
        def wait(label,check,**kwargs):
            events.append(label);assert check()
        ns={"canonical":lambda:checkpoint,"heartbeat_stage":lambda *a:None,"T":root,
            "h":SimpleNamespace(SNAP=snap,batch_count=lambda:final_count),"capture_cycle_snapshot":capture,
            "runtime":runtime,"mainnet_wait":wait,"identity":lambda:True,"match":lambda cp:True,
            "record":lambda name,value:records.append((name,value)),"json":json,"shutil":shutil}
        exec(code,ns)
        ns["capture_observer_bootstrap"]()
        dest=root/"handoff-observer-snapshot"
        return events,records,(dest/"qualification.json").is_file(),snap.exists()
events,records,qual,snap=capture_case()
assert events[0:2]==["capture","observer"] and records[0][0]=="mainnet-observer-snapshot" and qual and not snap
assert capture_case(checkpoint={**cp,"observedLatest":153})==([],[],False,False)
assert capture_case(final_count=29)[1:]==([],False,False)
assert capture_case(head={**block,"number":153})[1:]==([],False,False)
print("PASS: four capture scenarios; only a canonical read-only checkpoint produces an uploadable receipt.")
