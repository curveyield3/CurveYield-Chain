# Phase Zero infrastructure research (v1)

Research and measurements as of 2026-11-27. Distinguish observed results, upstream documented behavior, candidate configurations and estimates. Prices, free quotas and service terms may change; recheck before activation.

## Research priorities

1. Establish Nitro's actual minimum CPU, memory and storage for a nearly empty L3.
2. Qualify lightweight, intermittent and disposable-node operation.
3. Identify eligible free compute providers using measured resource needs.
4. Determine whether native replay removes the need for external database snapshots.
5. Measure unavoidable parent-chain operating costs, deployment costs and capital requirements.
6. Establish a permanent Cloudflare RPC address separate from replaceable execution compute.

## Resource findings

Published hardware guidance for established Arbitrum full nodes (historically around 64 GB RAM, 8 cores and TB-scale storage) is not a minimum for a new low-activity L3. The development measurements are significantly lower. See [full benchmark history](benchmarks-v1.md) for exact values, links, versions and failures.

- Whole local L1/L2/L3 stack: after startup ~309–338 MiB Docker memory; under hard caps 768 MiB/0.5 vCPU passed; 512 MiB/0.5 vCPU reached readiness but OOMed.
- Isolated L3: 256 MiB/0.1 vCPU passed two-minute idle and one simple transfer; 75–81 MiB steady sampled Docker memory, ~150 MiB after transfer. 384/512 MiB profiles also passed. Initial L3 home ~565 MiB.
- Empty-directory replay: 2.373 s to the published transaction, 91.06 MiB sampled Docker memory, 1.4 GiB reconstructed chain directory under 512 MiB/0.5 vCPU cap.
- Controlled replacement: 2.215 s to recovered old transaction; 4.584 s to new published transaction independently observed; ~74.28 MiB sampled Docker memory and 0.0496 vCPU after verification.
- These are small local development chains with preinitialized parent state, simplified validation and short windows; no production validation or long-duration endurance claim. Docker memory samples exclude some reclaimable cache and are not peak process memory. Measure actual cgroup peak, disk growth, request mix and latency under sustained activity before choosing hosting.

Initial tuning hypotheses (not applied or qualified as production settings): reduce Nitro database/trie/snapshot caches from large defaults where appropriate; exploratory cache budget previously discussed 128/64/64/32/16 MiB versus cited defaults 2048/1024/600/400/256 MiB. Verify exact flags and compatibility on pinned Nitro v3.12.4-960ca0a before applying. Slower polling/block production may reduce idle resource and RPC usage: candidate 1–5 s max block speed, 100–250 ms idle polling, 15–60 s parent polling, 30–60 s batch polling, 5–60 min max batch delay. The previously discussed empty batch setting is node.batch-poster.max-empty-batch-delay=0 (verify semantics on pinned version); assertion timing and dispute availability must not be reduced without evaluating protocol safety. Do not extrapolate Litro's development settings to production.

## Free compute candidates

| Provider / approach | Previously identified candidate capacity | Qualification required |
|---|---|---|
| GitHub Actions public repository | Standard Linux runner 4 vCPU, 16 GB RAM; six-hour job maximum | Bounded genuine development tests only; not perpetual general-purpose hosting |
| Google Compute Engine | Eligible e2-micro: shared CPU, 1 GB RAM, up to 30 GB standard persistent disk in eligible US regions | Billing eligibility, shared CPU, egress and external IPv4 charges; defer unless needed |
| Northflank | Sandbox/free allowance; earlier candidate 0.5 vCPU/1 GB | Verify current entitlement, always-on rules, storage and bandwidth |
| Render | Candidate 512 MB, 0.1 CPU free service | Idle sleep, persistent disk, restart and outbound connectivity limitations |
| Koyeb | Candidate 512 MB, 0.1 CPU, 2 GB SSD | Verify current quota, sleep behavior and usable storage |
| Google Cloud Run | Request-based free allowances | Request/idle CPU scheduling and ephemeral storage; not automatically suitable for continuous sequencing |
| Azure Container Apps | Consumption free grant | Idle behavior, storage and request charges |
| Owned hardware | Existing device if available | Reliability, connectivity, power and actual incremental cost |
| Oracle Always Free | Not available to this user | Excluded |

Earlier illustrative consumption-grant calculation: 180,000 vCPU-seconds and 360,000 GiB-seconds permit about 50 hours/month at 1 vCPU/2 GiB or 25 hours at 2 vCPU/4 GiB, assuming fully metered runtime. Provider-specific current terms control. No provider has yet been proven to host the public chain at zero recurring cost. GCE console: https://console.cloud.google.com/compute/instances ; free tier: https://cloud.google.com/free/docs/free-cloud-features#compute .

## Recovery and persistence

Native replay reproduced published transaction receipts, block hash and state/receipt/transaction roots from explicit empty directories, with snapshot download and sequencer feed disabled. Local parent remained available; genesis/configuration and rollup deployment information were retained. The original sequencer was stopped before replacement. Published canonical data is recoverable given the required parent history and configuration; unpublished transactions, signer credentials and any off-chain metadata are not automatically recovered. R2 snapshot storage is deferred, not ruled out forever. Public parent historical logs/calldata, latency, finality, recovery of a larger state and independently available validator/dispute handling remain to be qualified.

## Parent-chain cost research

Arbitrum One parent chosen over Nova. Earlier read-only blockchain RPC on 2026-11-27 returned eth_gasPrice=0x1312d00 (0.02 gwei). Historical illustrative Xai L3 parent-chain transactions (not the CurveYield rollup and not an exact BoLD benchmark):

| Operation | Gas used | Reported fee (ETH) |
|---|---:|---:|
| [Batch publication](https://arbiscan.io/tx/0xa2b55e66dcf02b58ed40c6bb992f418f3267cb18213aae43602b385636e9d037) | 106,602 | 0.000007465764468 |
| [Older stakeOnNewNode assertion](https://arbiscan.io/tx/0x26e0ce92e55d387fb60c1b30825a72ac10388fdf3ca9b197d551feab76f41477) | 310,516 | 0.00002180443352 |
| [Confirmation](https://arbiscan.io/tx/0x8d7a400c08e0b870fccd50d6b94439d8e2d0bb6642036d0b9a7afbd8aceb2ddc) | 95,408 | 0.000006679704896 |

Combined illustrative cost ~0.00003595 ETH/cycle; at one such cycle/day and hypothetical ETH=$2,000 this would be ~$2.16/month (30 days). Xai uses a different configuration and historical assertion mechanism; these fees do not establish CurveYield costs. Actual Arbitrum parent execution and L1 data components, batch sizes, finality, challenge costs, deployment, bridge creation and validator bond capital need separate measurements. A completely inactive chain may avoid new publication costs after pending obligations clear, but zero idle cost is unverified. Do not disable security-critical assertions or dispute response to achieve a budget.

## Primary upstream references

- https://docs.arbitrum.io/launch-arbitrum-chain/quickstart/l3-rollup-from-scratch
- https://github.com/OffchainLabs/arbitrum-litro
- https://github.com/OffchainLabs/nitro
- https://github.com/OffchainLabs/arbitrum-chain-sdk
- https://docs.arbitrum.io/run-a-node/nitro/cli-flags-reference
- https://docs.arbitrum.io/launch-arbitrum-chain/deploy/canonical-factory-contracts
- https://docs.arbitrum.io/launch-arbitrum-chain/run-a-node/high-availability-sequencer
- https://docs.github.com/en/actions/reference/limits
- https://docs.github.com/en/site-policy/github-terms/github-terms-for-additional-products-and-features

Next: qualify multi-provider parent RPC; see [RPC design](rpc-architecture-v1.md).
