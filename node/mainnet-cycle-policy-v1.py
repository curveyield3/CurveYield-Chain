"""Pure publication scheduling policy; no RPC, private keys or transaction submission.

Candidate for integration with mainnet-handoff-v3.py. Physical slots remain
the existing 1/2 alternation; position is logical, durable, and independent.
This module deliberately does not authorize or execute transactions.
"""
from dataclasses import dataclass
from itertools import product
import unittest

@dataclass(frozen=True)
class Decision:
    next_position: int
    due: bool
    fee_eligible: bool

def decide(position: int, pending: bool, unpublished: bool,
           minimum_fee_wei: int | None, base_fee_wei: int | None,
           predecessor_reconciled: bool) -> Decision:
    if type(position) is not int or not 1 <= position <= 4:
        raise ValueError("invalid cycle position")
    due = pending or (position == 4 and unpublished)
    valid = (type(minimum_fee_wei) is int and minimum_fee_wei > 0
             and type(base_fee_wei) is int and base_fee_wei >= 0)
    return Decision(position % 4 + 1, due,
                    bool(due and valid and base_fee_wei <= minimum_fee_wei
                         and predecessor_reconciled))

def pending_after(due: bool, canonical_target_confirmed: bool) -> bool:
    """Only positively reconciled canonical completion clears an obligation."""
    return due and not canonical_target_confirmed

class PolicyTests(unittest.TestCase):
    def test_matrix(self):
        for pos, pending, unposted, high, known, reconciled in product(
                range(1,5), *[(False,True)]*5):
            with self.subTest(pos=pos,pending=pending,unposted=unposted,
                              high=high,known=known,reconciled=reconciled):
                minimum = 20_000_000 if known else None
                base = 30_000_000 if high else 20_000_000
                d=decide(pos,pending,unposted,minimum,base,reconciled)
                self.assertEqual(d.next_position,pos%4+1)
                self.assertEqual(d.due,pending or (pos==4 and unposted))
                self.assertEqual(d.fee_eligible,
                                 d.due and known and not high and reconciled)
                self.assertEqual(pending_after(d.due,False),d.due)
                self.assertFalse(pending_after(d.due,True))
    def test_rotation(self):
        position,pending=1,False
        attempts=[]
        for n in range(1,10):
            fee=30_000_000 if n in (4,5) else 20_000_000
            d=decide(position,pending,True,20_000_000,fee,True)
            if d.fee_eligible: attempts.append(n)
            pending=pending_after(d.due,d.fee_eligible)
            position=d.next_position
        self.assertEqual(attempts,[6,8])
    def test_dynamic_floor(self):
        self.assertTrue(decide(4,False,True,40_000_000,40_000_000,True).fee_eligible)
        self.assertFalse(decide(4,False,True,10_000_000,20_000_000,True).fee_eligible)
        self.assertFalse(decide(4,False,True,None,20_000_000,True).fee_eligible)
        self.assertFalse(decide(4,False,True,20_000_000,None,True).fee_eligible)
    def test_bad_position(self):
        for pos in (0,5,-1,True,None):
            with self.assertRaises(ValueError):
                decide(pos,False,True,20_000_000,20_000_000,True)

if __name__ == "__main__":
    unittest.main()
