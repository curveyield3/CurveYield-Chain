# CurveYield Chain documentation (v1)

Consolidated project record, 2026-11-27.

| Document | Purpose |
|---|---|
| [Master plan and architecture](master-plan-v1.md) | Agreed direction, decisions, architecture and sequential milestone ledger |
| [Infrastructure research](research-v1.md) | Nitro requirements, tuning hypotheses, free compute, persistence and cost estimates |
| [Verified benchmark history](benchmarks-v1.md) | Complete original benchmark record, failure diagnoses, measured results and evidence links |
| [RPC and Cloudflare architecture](rpc-architecture-v1.md) | BlockPI-first parent routing, stable public RPC and qualification criteria |
| [Candidate parent RPC configuration](parent-rpc-v1.yaml) | Prior unvalidated, credential-free eRPC draft |

Current state: six of nine local-to-public qualification milestones completed. Next: multi-provider parent RPC integration. Local development chain ID 333333; public chain IDs pending. No public deployment yet.

Implementation: [existing benchmark workflow](../.github/workflows/nitro-benchmark.yml). Keep historical evidence immutable; increment document versions when replacing delivered documentation and update links. Distinguish measured results from hypotheses and current decisions from deferred options.
