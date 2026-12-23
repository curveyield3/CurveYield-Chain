"""Read-only journal-prefix evidence; never authorizes a write or skips reconciliation."""
import hashlib
import json
import re

ROOT_KEYS = ("hash", "stateRoot", "receiptsRoot", "transactionsRoot")
RECEIPT_KEYS = ("transactionHash", "blockNumber", "blockHash", "transactionIndex", "status", "contractAddress")

class PublishedPrefix:
    def __init__(self, manifest):
        block = manifest["block"]
        if (manifest.get("chainId") != 7333 or manifest.get("parentChainId") != 42161
            or not re.fullmatch(r"[0-9a-f]{64}", manifest.get("sha256", ""))
            or type(block.get("number")) is not int or block["number"] < 0
            or any(not re.fullmatch(r"0x[0-9a-fA-F]{64}", block.get(k, "")) for k in ROOT_KEYS)):
            raise ValueError("Invalid published snapshot identity")
        self.manifest = manifest
        self.count = 0
        self.closed = False
        self.digest = hashlib.sha256(b"CurveYield verified published journal prefix v1\0")
    
    def observe(self, entry, receipt):
        # Called only AFTER the existing recovery path has reconciled this entry.
        # Missing, nonterminal, changed, or post-checkpoint observations end
        # the contiguous prefix. Do not make new RPC calls to extend it.
        if self.closed:
            return
        try:
            expected = entry.get("lastReceipt") or entry.get("receipt")
            fields = {k: receipt[k] for k in RECEIPT_KEYS}
            if (entry["sequence"] != self.count + 1 or entry["state"] != "accepted"
                or not isinstance(expected, dict) or any(expected.get(k) != fields[k] for k in RECEIPT_KEYS)
                or fields["transactionHash"].lower() != entry["hash"].lower()
                or int(fields["blockNumber"], 16) > self.manifest["block"]["number"]
                or not re.fullmatch(r"0x[0-9a-fA-F]{64}", fields["blockHash"])):
                self.closed = True
                return
            payload = json.dumps({"entry": entry, "receipt": fields}, sort_keys=True,
                                 separators=(",", ":"), ensure_ascii=True).encode("ascii")
            self.digest.update(len(payload).to_bytes(8, "big"))
            self.digest.update(payload)
            self.count += 1
        except (KeyError, TypeError, ValueError, AttributeError):
            self.closed = True

    def result(self, journal_head):
        if not re.fullmatch(r"[0-9a-f]{40}", journal_head):
            return None
        return {"version": 1, "kind": "published-journal-prefix-observation",
                "authority": "evidence-only", "chainId": 7333, "parentChainId": 42161,
                "sourceRun": self.manifest["run"], "sourceConfigSha": self.manifest["configSha"],
                "snapshotSha256": self.manifest["sha256"], "block": self.manifest["block"],
                "journalHead": journal_head, "prefixCount": self.count,
                "prefixSha256": self.digest.hexdigest()}
