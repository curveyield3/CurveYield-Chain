# CurveYield Chain — launch handoff v29

2026-12-01 UTC. Supplements [v28](launch-handoff-v28.md), whose accepted deployment evidence and standing constraints remain in force. Current recovery configuration: [v104](../bridge/config-v104.json).

## Observed failure

- Incumbent [46692087769](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46692087769) ran on the production `mainnet-batch-cycle-v1` branch and reached the 360-minute timeout at 22:31 UTC. Its successor [46744166350](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46744166350) failed in eRPC's pinned Docker image download (EOF, exit 125). The incumbent waited for synchronization without checking successor failure.
- Immutable incumbent evidence records published block 38, batch 8. Arbitrum returned batch count 9 at 22:45 UTC. The public scanner had observed child block 125; there is no cycle snapshot artifact for the expired incumbent. Unpublished state cannot be claimed recovered. Preserve original deployment and scanner records and reconcile canonical receipts before any further deployment transaction.
- Both public RPC domains returned unavailable and the existing tunnel had zero connectors. No DNS, Access, signing role, contract or consensus changes are required by this diagnosis.

## Scoped repair

Existing mainnet handoff source and workflow only: retry digest-pinned Docker pulls (five attempts, bounded timeout and backoff); dispatch at minute 180 while retaining normal cutover at minute 270; poll exact successor workflow identity, retry terminal failures, and retain immutable synchronization evidence per attempt. At minute 300 preserve the clean database even without a synchronized successor, leaving one hour for upload and existing publication. A released but never-activated successor can be replaced; three completed post-release failures stop automatic replacement and retain the snapshot for diagnosis. Activation evidence prevents recovery of an older snapshot after another successor acquired active authority. Existing canonical checkpoint, nonce drain, exclusive signer, snapshot integrity, slot A transfer and slot B-only publication remain unchanged. No tests or unrelated workflow introduced.

Initial recovery uses the existing fresh-campaign startup and verified parent checkpoint from v104. No claim of live recovery until the RPC, canonical checkpoint, tunnel connection and actual startup evidence pass. Resume source verification only against contracts still deployed canonically; do not redeploy or replay orphaned transactions without the appropriate authorization.

For the remaining launch order and historical accepted artifacts, continue from [v28 section 4](launch-handoff-v28.md#4-resume-here--remaining-real-mainnet-deployment).
