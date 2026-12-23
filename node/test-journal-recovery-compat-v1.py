"""Ordinary offline reconciliation compatibility with invented receipts only."""
import importlib.util, pathlib, unittest
p=pathlib.Path(__file__).with_name("mainnet-journal-v1.py")
spec=importlib.util.spec_from_file_location("journal",p)
mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
class TestRecovery(unittest.TestCase):
    def fixture(self,authority):
        # Deliberately avoid __init__: no files, network, real accounts or signing.
        j=mod.Journal.__new__(mod.Journal)
        j.writer_authorized=authority
        j.admitting=True
        j.entries=[{"state":"accepted","hash":f"synthetic-{i}"} for i in range(91)]
        observations=[]
        def rpc(items):
            self.assertTrue(all(x["method"]=="eth_getTransactionReceipt" for x in items))
            return [{"id":x["id"],"result":{"transactionHash":x["params"][0],"status":"0x1","contractAddress":None,"blockNumber":"0x1","blockHash":"synthetic-block","transactionIndex":"0x0","gasUsed":"0x5208"}} for x in items]
        j.rpc=rpc
        j.accept=lambda entry,receipt: observations.append((entry["hash"],receipt["transactionHash"]))
        j.recover_entry=lambda entry: self.fail("Unexpected missing fixture receipt")
        return j,observations
    def test_legacy_and_native_elected_have_same_receipt_results(self):
        legacy,a=self.fixture(None)
        native,b=self.fixture(lambda:True)
        legacy.recover()
        native.recover()
        self.assertEqual(a,b)
        self.assertEqual(len(a),91)
        self.assertTrue(all(x==y for x,y in a))
    def test_not_elected_refuses_to_write(self):
        j,observations=self.fixture(lambda:False)
        with self.assertRaisesRegex(mod.JournalError,"Native writer authority unavailable"):
            j.recover()
        self.assertEqual(observations,[])
        self.assertFalse(j.admitting)
if __name__=="__main__": unittest.main()
