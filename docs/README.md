# CurveYield Chain documentation (v6)

Consolidated project record, 2026-11-27.

| Document | Purpose |
|---|---|
| [Master plan and architecture](master-plan-v5.md) | Agreed direction, decisions, architecture and sequential milestone ledger |
| [Infrastructure research](research-v1.md) | Nitro requirements, tuning hypotheses, free compute, persistence and cost estimates |
| [Verified benchmark history](benchmarks-v1.md) | Complete original benchmark record, failure diagnoses, measured results and evidence links |
| [RPC and Cloudflare architecture](rpc-architecture-v1.md) | BlockPI-first parent routing, stable public RPC and qualification criteria |
| [RPC qualification results](rpc-qualification-v1.md) | V7 failure, v8 repair and local replay, v9 public probes, outstanding archive and quota constraints |
| [Cloudflare testnet endpoint](cloudflare-rpc-v1.md) | Deployed edge, verification evidence, origin setup and limitations |
| [Public testnet deployment preflight](testnet-preflight-v2.md) | SDK configuration, verified factories, funding and signing prerequisites |
| [Candidate parent RPC configuration](parent-rpc-v2.yaml) | Updated candidate; private account setup still pending |

Current state: six of nine milestones fully completed; stage 0.0.7 locally qualified and public reads verified, private account qualification explicitly deferred. Stage 0.0.8 testnet edge deployed and offline behavior verified; active origin pending. Stage 0.0.9 read-only preflight completed; selected planning IDs mainnet 3333333 and testnet 33333333; recheck availability before deployment. Public blockchain not deployed: signer has 0.01 Arbitrum Sepolia ETH but SDK estimation still reports insufficient funds and signing hub does not support that parent yet.

Implementation: [existing benchmark workflow](../.github/workflows/nitro-benchmark.yml). Keep historical evidence immutable; increment document versions when replacing delivered documentation and update links. Distinguish measured results from hypotheses and current decisions from deferred options.

Historical versions: [master plan v4](master-plan-v4.md), [master plan v3](master-plan-v3.md), [master plan v2](master-plan-v2.md), [master plan v1](master-plan-v1.md), [RPC candidate v1](parent-rpc-v1.yaml). The [initial RPC design](rpc-architecture-v1.md) is supplemented by the qualification results and v2 config.
