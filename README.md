# CurveYield Chain

Phase 0.0 — local L3 development and resource qualification.

Target settlement: Arbitrum One (mainnet), Arbitrum Sepolia (testnet). Rollup data availability on parent chain; native Nitro recovery; BlockPI preferred among existing RPC providers; Cloudflare public RPC surface later.

First milestone: bounded GitHub Actions baseline using the upstream Litro local L1/L2/L3 bundle. Measure L3 process RSS/PSS and CPU, aggregate container resources and disk, and verify local RPC. No public hosting, production credentials or mainnet transactions. Resource limits and recovery/handover are subsequent milestones.

## Baseline v1 — 2026-11-27

[Successful run 46054998981](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46054998981) · [Evidence artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46054998981/artifacts/15225893387).

Pinned Litro v0.6.9, local L1/L2/L3 chain IDs 1337/412346/333333. Whole-stack sampled container memory 517.1 MiB initially, 308.5–338.2 MiB thereafter; L3 RSS 188.5 MiB initially and 114.5 MiB at final sample, PSS 79.4 MiB at final sample. Full bundle container writable layer reported 1.5 GB; virtual size 2.01 GB. Seven samples spanning approximately 68 seconds. Simplified development validation and snapshot-based startup; not a production resource guarantee. Next: bounded cold-start resource caps.

## Constrained cold starts v3 — 2026-11-27

[Run 46055483582](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46055483582) used the same image digest with swap disabled and limits applied before start. 1024 MiB/1 vCPU: passed, RPC readiness 3.06 s after container creation, 315.9 MiB final sampled memory. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46055483582/artifacts/15226501982). 768 MiB/0.5 vCPU: passed, readiness 6.24 s, 330.9 MiB final sampled memory. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46055483582/artifacts/15225794276). 512 MiB/0.5 vCPU: RPC readiness 6.30 s, subsequently OOMKilled=true, failed runtime check. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46055483582/artifacts/15226761311). Overall workflow conclusion failure reflects the intentionally explored insufficient-resource profile. Seven checks spanning roughly one minute for successful profiles. V2 run 46055276503 omitted TESTNODE_VARIANT (upstream defaults to l2); excluded from hardware conclusions, corrected in v3. These are whole development bundle limits, not isolated L3 or production validator requirements.

Next milestone: isolate L3 node from local parent stack and measure longer idle operation, transaction activity, and native replay; no public testnet or hosting deployed yet.

## Isolated L3 v4 — 2026-11-27

[Run 46056806926](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46056806926): same pinned Litro image, separate L1/L2 parent container, isolated L3 cgroup, swap disabled. All three profiles passed 13 idle samples over two minutes and a local one-wei transfer with verified receipt and recipient balance delta. 512 MiB / 0.5 vCPU: RPC readiness 2.147 s, steady idle Docker memory 62.2–63.12 MiB, post-transfer sample 124 MiB. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46056806926/artifacts/15226208438). 384 MiB / 0.25 vCPU: readiness 2.307 s, idle 58.02–62.08 MiB, post-transfer 132 MiB. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46056806926/artifacts/15226284057). 256 MiB / 0.1 vCPU: readiness 2.402 s, idle 75.11–80.81 MiB after initial sample, post-transfer 150.2 MiB; final idle RSS 132.25 MiB, PSS 97.08 MiB. [Evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46056806926/artifacts/15226268462). All three reported 565 MiB L3 home directory and no OOM. These are sampled development figures, not peak or production resource guarantees. Chain ID 333333 is retained for isolated development only: [registered Nativ3 Testnet ID](https://github.com/ethereum-lists/chains/blob/master/_data/chains/eip155-333333.json) conflicts with proposed public use. Public ID pending selection. Next milestone: native replay from an empty L3 database, with parent-chain data only.
