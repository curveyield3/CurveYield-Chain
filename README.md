# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v21.md)
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v2.md)
- [Active testnet deployment v2](docs/testnet-deployment-v2.json)
- [Active testnet chain info v2](node/chain-info-v2.json)
- [Active observer configuration v2](node/observer-v2.json)
- [Single-sequencer qualification overlay v1](node/sequencer-v1.json)
- [Yield Bridge design v4](docs/yield-bridge-v4.md)
- [Yield Bridge configuration v4](bridge/config-v4.json)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Current milestone

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery and replacement sequencing are verified locally, not yet on a public parent.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge verified offline; origin not connected. Stage 0.0.9: Active testnet v2: chain ID 7733 on Arbitrum Sepolia, parent deployment block 333243714, rollup 0x5ae53523bf38044375de1be2d97bbcbe1fc79790, 0.01 WETH initial validator bond. Mainnet ID 7333 on Arbitrum One, not deployed. Original Sepolia v1 and 7333 v3 are historical. Current testnet deployment is parent-finalized as of finalized block 333244023. Paced Tenderly RPC qualification and short no-wallet Watchtower startup passed ([run 46071346350](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46071346350)). Publication, active staking, live origin and persistent hosting remain pending.

Local development chain ID 333333 unchanged. **Testnet chain ID 7733** (Arbitrum Sepolia; v2 deployed). **Mainnet chain ID 7333** (planned Arbitrum One; not deployed).

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)

## Public testnet sequencing qualification

Read-only parent checks at 2026-11-27 22:06 UTC verified finalized block 333247706, SequencerInbox batchCount=1, Bridge delayedMessageCount=1 and the existing owner/authorized poster 0x064256591313eeb86a84a5cbcc4c6460791b96dd. Parent balance observed at 22:07 UTC: 0.053520727962724001 ETH. There is no post-genesis batch on the active rollup. The signing hub exposes only that signer's public address and gated transaction operations, not a Nitro-compatible signing endpoint. The prior v17 temporary-wallet funding submission was blocked and is not retried.

The sequencer overlay is composed after observer-v2.json using Nitro's native layered config files; keep the existing one-request-per-second parent pacer on loopback port 4008. It enables sequencing, delayed-message processing with normal merge finality, and batch posting, while keeping the RPC on loopback and the validator off. The 30s batch delay is for bounded qualification, not a production economics setting. The single-sequencer coordinator override is for one exclusive testnet instance only. No keys are stored in the repository. A securely provisioned, authorized, funded batch-poster wallet or compatible external signer is required before starting the posting runtime. See [official signer documentation](https://developer.arbitrum.io/launch-arbitrum-chain/integrations/bp-kms-signing-services). Do not export the owner key or reuse the old rollup's deposit. No runtime validation of this overlay, new workflow run, funding transaction or publication is claimed. Next: provision the operational signer through an authorized method, adapt the existing bounded workflow, submit a small active-rollup native deposit once, wait for parent safety, publish a batch and compare a fresh observer's exact block hash, state root and balance against the sequencer at that height.

## Yield Bridge

Use the pinned Apache-2.0 native Arbitrum Yield Bridge integration at `bridge/upstream`. Initialize the source with `git submodule update --init --recursive bridge/upstream`. Configuration and design are versioned; no token bridge deployment or strategy allocation is yet claimed.

Yield-bearing parent WETH is required. Planned mainnet uses a custom native ERC20 gas token (identity pending); existing testnet remains ETH-based.

Tradable token design requires an immediate-transfer tax and public delayed untaxed settlement; native fee token must remain Nitro-compatible.
