import importlib.util, pathlib, unittest
spec=importlib.util.spec_from_file_location("diag", pathlib.Path(__file__).with_name("journal-failure-category-v1.py"))
diag=importlib.util.module_from_spec(spec); spec.loader.exec_module(diag)
class TestCategory(unittest.TestCase):
    def test_known_categories(self):
        for prefix, category in diag.PREFIXES:
            with self.subTest(category=category):
                self.assertEqual(diag.journal_category(RuntimeError(prefix+" <private sentinel>")),category)
    def test_rpc(self):
        self.assertEqual(diag.journal_category(RuntimeError("eth_call failed (RPC -32000)")),"rpc_method_error")
    def test_other(self):
        self.assertEqual(diag.journal_category(RuntimeError("secret arbitrary text")),"unclassified_journal_error")
        self.assertEqual(diag.journal_category(TimeoutError("secret")),"recovery_deadline")
        self.assertEqual(diag.journal_category(OSError("secret")),"local_io_error")
if __name__=="__main__": unittest.main()
