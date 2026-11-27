# CurveYield Chain

Phase 0.0 — local L3 development and resource qualification.

Target settlement: Arbitrum One (mainnet), Arbitrum Sepolia (testnet). Rollup data availability on parent chain; native Nitro recovery; BlockPI preferred among existing RPC providers; Cloudflare public RPC surface later.

First milestone: bounded GitHub Actions baseline using the upstream Litro local L1/L2/L3 bundle. Measure L3 process RSS/PSS and CPU, aggregate container resources and disk, and verify local RPC. No public hosting, production credentials or mainnet transactions. Resource limits and recovery/handover are subsequent milestones.

## Baseline v1 — 2026-11-27

[Successful run 46054998981](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46054998981) · [Evidence artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46054998981/artifacts/15225893387).

Pinned Litro v0.6.9, local L1/L2/L3 chain IDs 1337/412346/333333. Whole-stack sampled container memory 517.1 MiB initially, 308.5–338.2 MiB thereafter; L3 RSS 188.5 MiB initially and 114.5 MiB at final sample, PSS 79.4 MiB at final sample. Full bundle container writable layer reported 1.5 GB; virtual size 2.01 GB. Seven samples spanning approximately 68 seconds. Simplified development validation and snapshot-based startup; not a production resource guarantee. Next: bounded cold-start resource caps.
