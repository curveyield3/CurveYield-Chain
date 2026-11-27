# CurveYield Chain documentation (v12)

Consolidated project record, 2026-11-27.

| Document | Purpose |
|---|---|
| [Master plan and architecture](master-plan-v12.md) | Agreed direction, decisions, architecture and sequential milestone ledger |
| [Infrastructure research](research-v1.md) | Nitro requirements, tuning hypotheses, free compute, persistence and cost estimates |
| [Verified benchmark history](benchmarks-v1.md) | Complete original benchmark record, failure diagnoses, measured results and evidence links |
| [RPC and Cloudflare architecture](rpc-architecture-v1.md) | BlockPI-first parent routing, stable public RPC and qualification criteria |
| [RPC qualification results](rpc-qualification-v1.md) | V7 failure, v8 repair and local replay, v9 public probes, outstanding archive and quota constraints |
| [Cloudflare testnet endpoint](cloudflare-rpc-v1.md) | Deployed edge, verification evidence, origin setup and limitations |
| [Public testnet deployment preflight](testnet-preflight-v2.md) | SDK configuration, verified factories, funding and signing prerequisites |
| [Verified testnet deployment](testnet-deployment-v1.json) | Actual core contracts, genesis, receipt and gas fee for testnet 7733 |
| [Candidate parent RPC configuration](parent-rpc-v2.yaml) | Updated candidate; private account setup still pending |

Current state: six local milestones fully completed; stage 0.0.7 private provider qualification deferred, 0.0.8 edge deployed and verified offline. Stage 0.0.9 core rollup deployed and verified on Arbitrum Sepolia, chain ID 7733. Observer startup and short idle qualification verified. Public sequencer v16 startup passed; publication timed out, refund and role revocation verified. V17 deposit safe, funding blocked and temporary role revoked. V19 read-only low-bond redeployment estimate passed; Watchtower remains blocked by public RPC archive access and rate limits. Batch publication, staking, ERC-20 token bridge and live origin pending. Remaining observed test ETH: 0.025825777534034.

Implementation: [existing benchmark workflow](../.github/workflows/nitro-benchmark.yml). Keep historical evidence immutable; increment document versions when replacing delivered documentation and update links. Distinguish measured results from hypotheses and current decisions from deferred options.

Historical versions: [master plan v11](master-plan-v11.md), [master plan v10](master-plan-v10.md), [master plan v9](master-plan-v9.md), [master plan v8](master-plan-v8.md), [master plan v7](master-plan-v7.md), [master plan v6](master-plan-v6.md), [master plan v5](master-plan-v5.md), [master plan v4](master-plan-v4.md), [master plan v3](master-plan-v3.md), [master plan v2](master-plan-v2.md), [master plan v1](master-plan-v1.md), [RPC candidate v1](parent-rpc-v1.yaml). The [initial RPC design](rpc-architecture-v1.md) is supplemented by the qualification results and v2 config.
