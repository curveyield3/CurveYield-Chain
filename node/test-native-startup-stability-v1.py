import importlib.util,pathlib,unittest
p=pathlib.Path(__file__).with_name("native-startup-stability-v1.py")
spec=importlib.util.spec_from_file_location("gate",p)
gate=importlib.util.module_from_spec(spec);spec.loader.exec_module(gate)
class Gate(unittest.TestCase):
    def run_fixture(self,values,seconds=12):
        t=[0.]
        def clock():return t[0]
        def sleep(dt):t[0]+=dt
        it=iter(values)
        def poll():return next(it,False)
        return gate.wait_stable(poll,monotonic=clock,sleep=sleep,seconds=seconds)
    def test_stable(self): self.assertEqual(self.run_fixture([True,True,True]),(True,[True,True,True]))
    def test_transient(self): self.assertEqual(self.run_fixture([True,False,True,True,True]),(True,[True,False,True,True,True]))
    def test_never_stable(self):
        ok,samples=self.run_fixture([True,False]*10,seconds=4)
        self.assertFalse(ok);self.assertEqual(len(samples),4)
    def test_error_is_not_authority(self):
        t=[0.]
        def fail():raise OSError("synthetic")
        ok,samples=gate.wait_stable(fail,monotonic=lambda:t[0],sleep=lambda dt:t.__setitem__(0,t[0]+dt),seconds=2)
        self.assertFalse(ok);self.assertEqual(samples,[False,False])
if __name__=="__main__":unittest.main()
