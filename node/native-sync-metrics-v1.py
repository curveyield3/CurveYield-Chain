"""Allowlisted numeric sync progress from pinned Nitro, no raw text."""
import re
FIELDS=("consensusSyncTargetMsgCount","maxMessageCount","msgCount","feedPendingMessageCount","batchSeen","batchProcessed","messageOfProcessedBatch","lastL1BlockNum","coordinatorMessageCount","consensusMaxMessageCount","executionSyncTarget","blockNum","messageOfLastBlock")
def extract_sync_metrics(line):
    out={}
    if "sequencer is not synced" not in line.lower():return out
    for field in FIELDS:
        match=re.search(r"(?<![A-Za-z0-9_])"+re.escape(field)+r"=(\d{1,20})(?:\s|$)",line)
        if match and int(match.group(1))<=2**64-1:out[field]=int(match.group(1))
    return out
