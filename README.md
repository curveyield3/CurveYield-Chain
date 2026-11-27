# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v16.md)
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v2.md)
- [Historical Sepolia deployment v2](docs/testnet-deployment-v2.json)
- [Historical Sepolia chain info v2](node/chain-info-v2.json)
- [Historical observer configuration v2](node/observer-v2.json)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Current milestone

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery and replacement sequencing are verified locally, not yet on a public parent.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge deployed and verified offline; origin not connected. Stage 0.0.9: two historical Arbitrum Sepolia core rollups were deployed with ID 7733, including v2 at parent block 333243714 with a 0.01 WETH initial validator bond. Those deployments used the wrong ID for the corrected project identity. Preserve their evidence; corrected testnet ID 7333 confirmed; deployment preparation underway. Paced Tenderly qualification v21 passed (8/8, zero 429s, one-second spacing). Last observed parent balance 0.053672472474474001 ETH.

Local development chain ID 333333 unchanged. **Mainnet chain ID 7733** (planned parent Arbitrum One; not deployed). **Testnet chain ID 7333** confirmed; deployment preparation underway. The current node config describes the historical Sepolia rollup, not the corrected testnet. No live origin or mainnet deployment.

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)
