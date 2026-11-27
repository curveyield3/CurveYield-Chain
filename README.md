# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v14.md)
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v2.md)
- [Verified testnet deployment](docs/testnet-deployment-v2.json)
- [Testnet chain info](node/chain-info-v2.json)
- [Observer configuration](node/observer-v2.json)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Current milestone

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery and replacement sequencing are verified locally, not yet on a public parent.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge https://testnet-rpc.curveyield.org deployed and verified offline; origin not connected. Stage 0.0.9: replacement CurveYield Testnet 7733 core contracts deployed and verified on Arbitrum Sepolia, parent block 333243714, 0.01 WETH initial validator bond. Actual fee 0.00015330505956 ETH; observed remaining balance 0.025672472474474 ETH. Prior v1 observer and sequencer results are historical; replacement node bootstrap, batch publication, active validator and origin pending. Paced Tenderly qualification v21 passed (8/8 requests, zero 429s, 1 second minimum spacing). Original deposit remains on the retired rollup.

Local development chain ID 333333 unchanged. Public testnet chain ID 7733 deployed; mainnet planning ID 3333333, candidate shorter alternative 7333, not deployed. Production validator requirements and actual operating costs remain unresolved. No live Nitro hosting service or mainnet deployment yet.

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)
