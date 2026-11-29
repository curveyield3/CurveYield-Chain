# CurveYield Chain documentation (v39)

Consolidated project record, 2026-11-28. Mainnet permissionless sequencing removed by user directive; [launch design v39](yield-bridge-v39.md) controls over historical election requirements and defers the economic features listed there until after deployment.

| Document | Purpose |
|---|---|
| [Launch handoff v11](launch-handoff-v11.md) | **Current continuation point:** accepted artifacts, evidence, decisions and actual remaining launch work; read first |
| [Master plan and architecture](master-plan-v22.md) | Agreed direction, decisions, architecture and sequential milestone ledger |
| [Phase 1 contract assembly v8](phase1-contract-assembly-v8.md) | Historical verified component evidence; election work no longer required |
| [Mainnet deployment roadmap v56](mainnet-deployment-roadmap-v56.md) | Standard authorized-sequencer launch roadmap |
| [Infrastructure research](research-v1.md) | Nitro requirements, tuning hypotheses, free compute, persistence and cost estimates |
| [Verified benchmark history](benchmarks-v1.md) | Complete original benchmark record, failure diagnoses, measured results and evidence links |
| [RPC and Cloudflare architecture](rpc-architecture-v1.md) | BlockPI-first parent routing, stable public RPC and qualification criteria |
| [RPC qualification results](rpc-qualification-v1.md) | V7 failure, v8 repair and local replay, v9 public probes, outstanding archive and quota constraints |
| [Cloudflare testnet endpoint](cloudflare-rpc-v1.md) | Deployed edge, verification evidence, origin setup and limitations |
| [Public testnet deployment preflight](testnet-preflight-v2.md) | SDK configuration, verified factories, funding and signing prerequisites |
| [Active testnet deployment v2](testnet-deployment-v2.json) | Actual core contracts, genesis, receipt and gas fee for testnet 7733 |
| [Launch design v39](yield-bridge-v39.md) | Pinned native bridge, mandatory yield-bearing WETH, custom gas token and strategy requirements |
| [Production infrastructure v4](production-infrastructure-v4.md) | Private validator runtime and bounded alternating-workflow startup plan; permanent hosting deferred |
| [Candidate parent RPC configuration](parent-rpc-v2.yaml) | Updated candidate; private account setup still pending |

Historical state (use launch handoff for current status): Active testnet v2: chain ID 7733 on Arbitrum Sepolia, parent deployment block 333243714, rollup 0x5ae53523bf38044375de1be2d97bbcbe1fc79790, 0.01 WETH initial validator bond. Mainnet ID 7333 on Arbitrum One, not deployed. Original Sepolia v1 and 7333 v3 are historical. Current testnet deployment is parent-finalized as of finalized block 333244023. Paced Tenderly RPC qualification and short no-wallet Watchtower startup passed. Signer 2 is authorized and funded on Arbitrum Sepolia; the first native deposit succeeded at parent block 333271280 and awaits parent safety. Blockchain Operations Hub v35 and the dedicated signer route are deployed. Authenticated signing, batch publication and independent replay subsequently passed in [run 46087750119](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119). Active staking, live origin and persistent hosting remain pending. See the [current sequencing record](../README.md#public-testnet-sequencing-qualification) and [sequencer overlay v2](../node/sequencer-v2.json). Historical master plan evidence remains unchanged.

Implementation: [existing benchmark workflow](../.github/workflows/nitro-benchmark.yml). Keep historical evidence immutable; increment document versions when replacing delivered documentation and update links. Distinguish measured results from hypotheses and current decisions from deferred options.

Historical versions: [master plan v21](master-plan-v21.md), [master plan v20](master-plan-v20.md), [master plan v19](master-plan-v19.md), [master plan v18](master-plan-v18.md), [master plan v17](master-plan-v17.md), [master plan v16](master-plan-v16.md), [master plan v15](master-plan-v15.md), [master plan v14](master-plan-v14.md), [master plan v13](master-plan-v13.md), [master plan v12](master-plan-v12.md), [master plan v11](master-plan-v11.md), [master plan v10](master-plan-v10.md), [master plan v9](master-plan-v9.md), [master plan v8](master-plan-v8.md), [master plan v7](master-plan-v7.md), [master plan v6](master-plan-v6.md), [master plan v5](master-plan-v5.md), [master plan v4](master-plan-v4.md), [master plan v3](master-plan-v3.md), [master plan v2](master-plan-v2.md), [master plan v1](master-plan-v1.md), [RPC candidate v1](parent-rpc-v1.yaml). The [initial RPC design](rpc-architecture-v1.md) is supplemented by the qualification results and v2 config.
