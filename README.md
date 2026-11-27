# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v4.md)
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v1.md)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Current milestone

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery and replacement sequencing are verified locally, not yet on a public parent.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge https://testnet-rpc.curveyield.org deployed and verified in offline mode; origin not connected. Stage 0.0.9: read-only official SDK preflight completed; public rollup not deployed. Existing signer has zero Arbitrum Sepolia ETH and the blockchain signing hub does not support Arbitrum Sepolia yet. Candidate IDs 3333333 (testnet), 33333333 (mainnet) remain proposed. Next: resolve funding, supported signer and chain parameters, then prepare the exact deployment.

Local chain ID: 333333 (upstream development ID; already registered elsewhere, not selected for public deployment). Public chain IDs, production validator requirements and actual operating costs remain unresolved. No public blockchain or Nitro hosting service deployed.

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)
