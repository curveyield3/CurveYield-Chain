# CurveYield independent backup node — candidate, not enabled

## Purpose
Keep RPC and chain recovery available if the primary runner or hosting account is unavailable. The four-position logical publication schedule is independent of the alternating physical runner slots. A deferred publication is an immutable target block/hash watermark, not a count of transactions.

## Topology
- Existing primary repository remains canonical control plane, journal and evidence authority; existing configuration and deployed contract identities remain unchanged.
- A private personal-account repository may hold the same reviewed node software and run a separate read-only observer. Do not copy signing credentials, raw transaction archives, or production tunnel credentials during repository setup.
- Initially the observer reads canonical parent state and authorized durable snapshots/journal using least-privilege access. Validate genesis, chain IDs, exact checkpoint roots, configuration/binary and snapshot hashes; never present an unverified replica as current.
- Secondary public RPC may serve explicitly labeled last-verified read-only state if supported. Pending write requests are not acknowledged as accepted unless durably accepted by the active authorized node.
- Cross-repository GitHub concurrency groups are not a shared lock. A single authoritative promotion decision is mandatory before any signer-capable process. No independent duplicate production keys.

## Recovery and publication rules
1. Standby health checks report verified height, checkpoint identity, lag, and availability. Primary remains active while healthy.
2. On failure, independently establish the prior active process has terminated and reconcile actual canonical parent receipts and outstanding operational nonce state. Ambiguous write results block promotion to signing, not read-only service.
3. Restore the latest independently verified snapshot and reconcile the journal. Confirm the exact target block/hash and all stock integrity checks.
4. Promotion must be fenced by the canonical controller. Any production signing credential access must be confined to the single verified active authority; do not distribute persistent credentials to multiple independently activated nodes.
5. The logical cycle position and outstanding publication target follow canonical handoff evidence. Only position four schedules new publication. If a prior target remains incomplete, a successor may finish it only at the current verified fee floor under the existing maximum priority fee. Every confirmed partial batch advances the observed checkpoint; it never clears the full target until that exact block is independently canonical.
6. No indefinite wait for fees at rotation; persist fee deferral separately from infrastructure failure. No repeated submission of an uncertain transaction. Restart/rotation must not create additional publication obligations.

## Evidence
Durable sanitized records include run and predecessor IDs, logical position, stage, timestamp, error class and diagnostic reason, snapshot/checkpoint identity, outstanding target, fee observations, retry/recovery outcome, and verified resolution. Never record secret material or raw signed transactions. The daily maintenance review reads canonical error and resolution records, not ephemeral console output alone.

## Rollout gates
- Confirm the private personal repo URL/owner; verify exact reviewed source and no production secrets.
- Run read-only standby first; compare head and checkpoint with primary.
- Simulate primary timeout, network outage, stale snapshot, mismatched roots, partial multi-batch progress, duplicate promotion, uncertain receipt, and recovery without broadcast.
- Only then review the exclusive promotion arrangement. A standby is not a second independent sequencer or signer.
- Production activation is not part of this draft; no new transaction or credentials are required to test it.
