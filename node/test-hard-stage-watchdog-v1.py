import importlib.util,pathlib,unittest,ast
root=pathlib.Path(__file__).parent
spec=importlib.util.spec_from_file_location("watchdog",root/"mainnet-watchdog-v1.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class HardDeadline(unittest.TestCase):
    def test_no_extension(self):
        obs={"stage":"Verify public RPC origin","stage_since":10,"progress_since":999,"group_since":8}
        self.assertEqual(m.hard_stage_started(obs),10)
        obs["stage"]="Recover durable journal 90/91"
        self.assertEqual(m.hard_stage_started(obs),8)
    def test_budget(self):
        p={"mode":"testing","testing_multiplier":2,"production_multiplier":4,"stage_seconds":{"Active local node health":3.125},"legacy_bounds_seconds":{},"phase_seconds":{"activate":34,"finish":60}}
        self.assertEqual(m.budget(p,"activate","Active local node health",True)[0],6.25)
        self.assertEqual(m.budget(p,"activate","Scheduled node serving interval",True)[0],20)
        self.assertEqual(m.budget(p,"activate","Serving local health check",True)[0],6)
        p["mode"]="production"
        self.assertEqual(m.budget(p,"activate","Active local node health",True)[0],12.5)
    def test_wait_deadline_not_extended(self):
        tree=ast.parse((root/"mainnet-handoff-v3.py").read_text())
        fn=next(x for x in tree.body if isinstance(x,ast.FunctionDef) and x.name=="mainnet_wait")
        assignments=[x for x in ast.walk(fn) if isinstance(x,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="deadline" for t in x.targets)]
        self.assertEqual(len(assignments),1)
if __name__=="__main__":unittest.main()
