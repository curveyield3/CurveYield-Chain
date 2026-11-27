# Phase 0.0.7 — Parent RPC qualification (v1)

Recorded 2026-11-27. Scope: bounded local Nitro integration and live read-only public parent RPC probes. No new paid account, public L3, or Cloudflare deployment. Private BlockPI and other freemium account endpoints are not configured in this repository; live authenticated account qualification remains pending.

## Pinned router

eRPC 0.5.0, image `ghcr.io/erpc/erpc@sha256:1d0687aa7b8eb13253a5802e0d56e23a39a0add25b4defd22eeb4985ef654c5c`. Reuse native router capabilities; no custom production proxy. Bind locally/private only; no external cache or database.

## Local failure and correction

[V7 run 46059307648](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059307648) failed after basic read failover passed. Default selection policy's tier subset could exclude the backup from a particular method retry pool. Nitro's parent eth_call for the local validator wallet owner returned simulated 503 after three primary attempts; the logs showed one eligible upstream, not OOM or invalid chain configuration. [Failure evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059307648/artifacts/15227104438), SHA-256 29d1bfbe030af0a0966f0a32a5687364ee5dbedf5875b37d8ce7fcbbb26fd94f.

V8 replaced the tier exclusion with ordered primary and fallback groups, retaining eligible backups for per-request retry. It also corrected dispatch predicates for manual replay/handover and added startup failure diagnostics. No Nitro binary modifications.

[V8 run 46059448090](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059448090) succeeded:
- Router config validation: zero errors, warnings or notices.
- Healthy primary served eth_getBalance. Simulated primary 429 and 503 each recovered via fallback, with direct parent result matching.
- Router sampled Docker memory 18.26–18.99 MiB and CPU 0.02–0.23% of one CPU during the three probes; not a measured peak or sustained idle load.
- With primary kept unavailable, Nitro boot readiness 2.137 s; local transfer executed and published in batch 8.
- Empty-database replay recovered the transaction in 2.216 s; block hash, state root, receipts root, transactions root, receipt fields and balance matched.
- Fixture recorded 19,895 HTTP events total, including 9,778 failed primary method attempts during mode 503 (method counts; not billed provider RUs). Fallback served eth_call, eth_getLogs, block/transaction methods, eth_estimateGas, eth_sendRawTransaction and receipts. Eight successful fallback eth_sendRawTransaction calls observed across the development run; not proof of ambiguous-broadcast deduplication or production nonce safety.
- Accelerated Litro local chain has aggressive polling, batch and staking settings. These counts are not an idle production RPC estimate. Long-window real-parent usage, failure backoff, credit-weighted budgets and persistent quota accounting across rotating instances remain unqualified.
- [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059448090/artifacts/15227797629), SHA-256 f5fb93ad51b598113e5788216b207550a19c3ce3c7c9964d3189c8f35e48ced2.

## Public read-only qualification

[V9 run 46059657471](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059657471) succeeded under its scoped acceptance criteria: router chain ID, head, historical block and bounded log query returned valid responses, with matching historical block hash against a direct provider. This is not full independent provider consensus or archive-state qualification. Public router sampled 21.66 MiB Docker memory and 0.05% CPU. Each direct/provider route was probed with five methods. No public transactions submitted.

| Chain | Official direct | PublicNode direct | eRPC |
|---|---|---|---|
| Arbitrum One 42161 | 403 on all five methods | Chain ID/head/block passed; logs and historical balance 403 | Chain ID/head/block/logs passed; old balance unavailable (personal archive token required) |
| Arbitrum Sepolia 421614 | 403 on all five methods | Chain ID/head/block/logs passed; historical balance 403 | Chain ID/head/block/logs passed; old balance unavailable (historical state missing) |

Historical One block 100000000 hash: 0xb5aeb03c97e45c59596b70905d077663bccfea4533bf3b2c3264871725ea86a8. Sepolia block 10000000 hash: 0xbad8f489ceacb174592314f940582338c783de7b1d17119588286e410dca0b68. Both matched PublicNode directly and through the router; likely same underlying provider, not independent two-provider verification. Empty log query on zero address is a limited method-availability probe, not evidence of all contract logs.

Direct PublicNode chain-ID/head/historical-block latency ranged 78–109 ms; individual router requests 0.5–47.66 ms (may include internal state-poller answers, not a general latency advantage). Official endpoint 403s are from this runner/request context; do not assume global outage or bypass provider restrictions. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46059657471/artifacts/15227099998), SHA-256 74a655bea0208018de1ccb6a856d138252b71b87c79d10932ed0d3c2c8d7cc74.

## Deployment candidate and open work

[Updated candidate configuration](parent-rpc-v2.yaml) uses the qualified selection-policy pattern and includes official/PublicNode fallbacks for both chains. Private URLs must be supplied securely. No account budget values have been invented.

Observed existing blockchain hub inventory: 2026-11-27 19:48 UTC, Arbitrum One chain 42161, one healthy provider, latency 110 ms; no Arbitrum Sepolia entry. This does not establish private provider identities, quotas or endpoints.

To complete account-level qualification: securely provide BlockPI Arbitrum One and Sepolia endpoint URLs and any other already-owned endpoint URLs through an appropriate secret store (never public commits, artifacts or chat); check account plan limits and archive capabilities; verify actual historical contract logs, calldata, receipts, state, method credit costs and error handling; test real-parent idle/replay request volume and quota enforcement before deployment. Local 429/503 tests do not prove provider-wide monthly limit enforcement. The validated local router pattern is ready for further integration; full authenticated-provider qualification is still open.

Public RPC and Cloudflare adapter remain distinct from the private parent router. No Cloudflare deployment in this phase.
