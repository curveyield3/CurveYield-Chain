# CurveYield Chain documentation (v17)

Consolidated project record, 2026-11-27.

| Document | Purpose |
|---|---|
| [Master plan and architecture](master-plan-v17.md) | Agreed direction, decisions, architecture and sequential milestone ledger |
| [Infrastructure research](research-v1.md) | Nitro requirements, tuning hypotheses, free compute, persistence and cost estimates |
| [Verified benchmark history](benchmarks-v1.md) | Complete original benchmark record, failure diagnoses, measured results and evidence links |
| [RPC and Cloudflare architecture](rpc-architecture-v1.md) | BlockPI-first parent routing, stable public RPC and qualification criteria |
| [RPC qualification results](rpc-qualification-v1.md) | V7 failure, v8 repair and local replay, v9 public probes, outstanding archive and quota constraints |
| [Cloudflare testnet endpoint](cloudflare-rpc-v1.md) | Deployed edge, verification evidence, origin setup and limitations |
| [Public testnet deployment preflight](testnet-preflight-v2.md) | SDK configuration, verified factories, funding and signing prerequisites |
| [Active testnet deployment v2](testnet-deployment-v2.json) | Actual core contracts, genesis, receipt and gas fee for testnet 7733 |
| [Candidate parent RPC configuration](parent-rpc-v2.yaml) | Updated candidate; private account setup still pending |

Current state: testnet ID 7733 and mainnet ID 7333 are the authoritative project choices. Active testnet v2 is deployed on Arbitrum Sepolia with verified 0.01 WETH initial bond; Dockerfile v6 restores observer-v2.json. The already-created v3 Sepolia rollup with ID 7333 and original v1 deployment remain historical. Mainnet on Arbitrum One is planned, not deployed. Paced Tenderly v21 qualification passed; observer, publication, active validator and live origin remain pending. Last observed parent balance 0.053520727962724001 ETH.

Implementation: [existing benchmark workflow](../.github/workflows/nitro-benchmark.yml). Keep historical evidence immutable; increment document versions when replacing delivered documentation and update links. Distinguish measured results from hypotheses and current decisions from deferred options.

Historical versions: [master plan v16](master-plan-v16.md), [master plan v15](master-plan-v15.md), [master plan v14](master-plan-v14.md), [master plan v13](master-plan-v13.md), [master plan v12](master-plan-v12.md), [master plan v11](master-plan-v11.md), [master plan v10](master-plan-v10.md), [master plan v9](master-plan-v9.md), [master plan v8](master-plan-v8.md), [master plan v7](master-plan-v7.md), [master plan v6](master-plan-v6.md), [master plan v5](master-plan-v5.md), [master plan v4](master-plan-v4.md), [master plan v3](master-plan-v3.md), [master plan v2](master-plan-v2.md), [master plan v1](master-plan-v1.md), [RPC candidate v1](parent-rpc-v1.yaml). The [initial RPC design](rpc-architecture-v1.md) is supplemented by the qualification results and v2 config.
