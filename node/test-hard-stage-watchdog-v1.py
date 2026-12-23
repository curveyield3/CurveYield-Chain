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
        self.assertEqual(m.budget(p,"activate","Active local node health",True)[0],12.5)
        self.assertEqual(m.budget(p,"activate","Scheduled node serving interval",True)[0],20)
        self.assertEqual(m.budget(p,"activate","Serving local health check",True)[0],12)
        p["mode"]="production"
        self.assertEqual(m.budget(p,"activate","Active local node health",True)[0],12.5)
    def test_approved_subsecond_floor(self):
        p={"mode":"testing","testing_multiplier":2,"production_multiplier":4,"stage_seconds":{"activate::Recover durable journal#1":0.035007,"Active local node health":0.3,"Other":1.25},"legacy_bounds_seconds":{},"phase_seconds":{"activate":34}}
        self.assertEqual(m.budget(p,"activate","Recover durable journal 0/91",False,"activate::Recover durable journal#1")[0],1.0)
        self.assertEqual(m.budget(p,"activate","Active local node health")[0],1.0)
        self.assertEqual(m.budget(p,"activate","Other")[0],5.0)
        self.assertEqual(m.budget(p,"activate","Missing")[0],136)
    def test_mixed_journal_workload_is_separate_and_bounded(self):
        p={"mode":"testing","testing_multiplier":2,"production_multiplier":4,"stage_seconds":{"activate::Recover durable journal#1":0.035007},"legacy_bounds_seconds":{},"phase_seconds":{"activate":60}}
        self.assertEqual(m.budget(p,"activate","Recover durable journal 4/94",False,"activate::Recover durable journal#1")[0],1.0)
        self.assertEqual(m.budget(p,"activate","Reconcile durable journal receipts and writes 4/94")[0],68)
        obs={"stage":"Reconcile durable journal receipts and writes 93/94","stage_since":10,"group_since":8}
        self.assertEqual(m.hard_stage_started(obs),8)
        p["stage_seconds"]["activate::Reconcile durable journal receipts and writes#1"]=1.2
        self.assertEqual(m.budget(p,"activate","Reconcile durable journal receipts and writes 93/94",False,"activate::Reconcile durable journal receipts and writes#1")[0],4.8)
    def test_short_historical_multiplier_boundary(self):
        p={"mode":"testing","testing_multiplier":2,"production_multiplier":4,"stage_seconds":{"Short":59.99,"Minute":60,"Long":120},"legacy_bounds_seconds":{},"phase_seconds":{"activate":120}}
        self.assertAlmostEqual(m.budget(p,"activate","Short")[0],239.96)
        self.assertEqual(m.budget(p,"activate","Minute")[0],120)
        self.assertEqual(m.budget(p,"activate","Long")[0],240)
        p["mode"]="production"
        self.assertEqual(m.budget(p,"activate","Minute")[0],240)
    def test_wait_deadline_not_extended(self):
        tree=ast.parse((root/"mainnet-handoff-v3.py").read_text())
        fn=next(x for x in tree.body if isinstance(x,ast.FunctionDef) and x.name=="mainnet_wait")
        assignments=[x for x in ast.walk(fn) if isinstance(x,ast.Assign) and any(isinstance(t,ast.Name) and t.id=="deadline" for t in x.targets)]
        self.assertEqual(len(assignments),1)
if __name__=="__main__":unittest.main()
