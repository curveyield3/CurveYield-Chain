#!/usr/bin/env python3
import importlib.util
import pathlib
import unittest

spec=importlib.util.spec_from_file_location("checkpoint",pathlib.Path(__file__).with_name("journal-prefix-checkpoint-v1.py"))
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

def checkpoint():
    return {"chainId":7333,"parentChainId":42161,"sha256":"1"*64,"run":"100","configSha":"2"*40,
            "block":{"number":10,**{k:"0x"+"3"*64 for k in mod.ROOT_KEYS}}}
def entry(seq,block,state="accepted"):
    tx="0x"+f"{seq:064x}"
    receipt={"transactionHash":tx,"blockNumber":hex(block),"blockHash":"0x"+"4"*64,
             "transactionIndex":"0x0","status":"0x1","contractAddress":None}
    return {"sequence":seq,"state":state,"hash":tx,"receipt":receipt},receipt

class Proof(unittest.TestCase):
    def test_contiguous_cutoff(self):
        p=mod.PublishedPrefix(checkpoint())
        for seq,block in [(1,8),(2,10),(3,11),(4,9)]:
            p.observe(*entry(seq,block))
        r=p.result("5"*40)
        self.assertEqual(r["prefixCount"],2)
        self.assertEqual(r["authority"],"evidence-only")
        self.assertEqual(r["block"],checkpoint()["block"])
        self.assertEqual(len(r["prefixSha256"]),64)
    def test_pending_ends_prefix(self):
        p=mod.PublishedPrefix(checkpoint());p.observe(*entry(1,8,"pending"));p.observe(*entry(2,8))
        self.assertEqual(p.result("5"*40)["prefixCount"],0)
    def test_receipt_disagreement(self):
        p=mod.PublishedPrefix(checkpoint());e,r=entry(1,8);p.observe(e,{**r,"status":"0x0"})
        self.assertEqual(p.result("5"*40)["prefixCount"],0)
    def test_digest_binds_exact_record(self):
        a,b=mod.PublishedPrefix(checkpoint()),mod.PublishedPrefix(checkpoint())
        e,r=entry(1,8);a.observe(e,r);b.observe({**e,"metadata":"different"},r)
        self.assertNotEqual(a.result("5"*40)["prefixSha256"],b.result("5"*40)["prefixSha256"])
    def test_no_receipt_stops(self):
        p=mod.PublishedPrefix(checkpoint());e,r=entry(1,8);p.observe(e,None)
        self.assertEqual(p.result("5"*40)["prefixCount"],0)
    def test_invalid_snapshot_rejected(self):
        with self.assertRaises(ValueError):mod.PublishedPrefix({**checkpoint(),"chainId":1})

if __name__=="__main__":
    unittest.main()
