import ast, importlib.util, pathlib, unittest
root=pathlib.Path(__file__).parent
spec=importlib.util.spec_from_file_location("metrics",root/"native-sync-metrics-v1.py")
mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
class NativeSync(unittest.TestCase):
    def test_allowlisted_only(self):
        self.assertEqual(mod.extract_sync_metrics("WARN sequencer is not synced msgCount=91 batchSeen=28 coordinatorMessageCount=90 secret=hidden"),{"msgCount":91,"batchSeen":28,"coordinatorMessageCount":90})
    def test_invalid_or_unrelated(self):
        self.assertEqual(mod.extract_sync_metrics("sequencer is not synced msgCount=18446744073709551616 other=1"),{})
        self.assertEqual(mod.extract_sync_metrics("other event msgCount=1"),{})
    def test_callback_logic(self):
        # Extract the exact nested readiness predicate, using synthetic states.
        t=ast.parse((root/"mainnet-handoff-v3.py").read_text())
        f=next(n for n in ast.walk(t) if isinstance(n,ast.FunctionDef) and n.name=="native_ready")
        code=compile(ast.Module(body=[f],type_ignores=[]),"<fixture>","exec")
        for synced,chosen,expected in [(False,True,None),(True,False,None),(False,False,None),(True,True,True)]:
            ns={"synchronized":lambda:synced,"authority":lambda:chosen}
            exec(code,ns);self.assertIs(ns["native_ready"](),expected)
if __name__=="__main__":unittest.main()
