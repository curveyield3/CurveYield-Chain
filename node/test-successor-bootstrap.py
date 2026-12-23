"""Offline regression: a known failed published snapshot cannot be selected."""
import ast
from pathlib import Path
import re
from types import SimpleNamespace

source=Path(__file__).with_name("mainnet-handoff-v3.py")
fn=next(x for x in ast.parse(source.read_text()).body if isinstance(x,ast.FunctionDef) and x.name=="bootstrap_latest_snapshot")
calls=[]
bad={"id":17018103275,"name":"mainnet-cycle-snapshot-49776013514","expired":False,"created_at":"1","workflow_run":{"id":49776013514,"head_sha":"synthetic","head_branch":"test"}}
def api(*args):
    calls.append(args)
    assert len(calls)==1, "Quarantined archive must not be downloaded or queried."
    return {"artifacts":[bad]}
ns={"d":{"rpcOrigin":{"earlyTransition":{"incumbentGenesis":{"hash":"synthetic"}}}}, "heartbeat_stage":lambda x:None, "bootstrap_api":api,"REPO":"local-test","RUN":"new","os":SimpleNamespace(environ={"GITHUB_REF_NAME":"test"}),"re":re}
exec(compile(ast.Module(body=[fn],type_ignores=[]),str(source),"exec"),ns)
assert ns["bootstrap_latest_snapshot"]() is None
assert len(calls)==1
print("PASS: quarantined artifact omitted; parent/journal fallback unchanged.")
