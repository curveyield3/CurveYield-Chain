# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v18.md)
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v2.md)
- [Active testnet deployment v3](docs/testnet-deployment-v3.json)
- [Active testnet chain info v3](node/chain-info-v3.json)
- [Active observer configuration v3](node/observer-v3.json)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Current milestone

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery and replacement sequencing are verified locally, not yet on a public parent.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge deployed and verified offline; origin not connected. Stage 0.0.9: active CurveYield Testnet 7333 v3 deployed and verified on Arbitrum Sepolia at parent block 333244942 with a 0.01 WETH initial validator bond. Sepolia v1/v2 (7733) are historical. Paced Tenderly RPC passed against 7333 (8/8 requests, zero 429s, one-second minimum spacing). Last observed parent balance 0.053520727962724001 ETH. Observer, batch publication, active validator and live origin pending.

Local development chain ID 333333 unchanged. **Testnet chain ID 7333** (Arbitrum Sepolia; v3 deployed). **Mainnet chain ID 7733** (planned Arbitrum One; not deployed).

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)
