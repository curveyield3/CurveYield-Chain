# CurveYield Chain

EVM-compatible optimistic L3 development using upstream Arbitrum Nitro / Orbit. Target settlement: Arbitrum One for mainnet, Arbitrum Sepolia for public testnet. Rollup data availability on the parent chain; BlockPI preferred among existing freemium parent RPC accounts.

## Resume work here

**[Launch handoff v25 — accepted deployment evidence and mainnet RPC connector continuation](docs/launch-handoff-v25.md).** Read this before any implementation. It supersedes historical pending labels, preserves actual qualification scope and prevents repeated work. [Agent continuation instructions](AGENTS.md).

## Documentation

The complete project plan, architecture, research, benchmark measurements, recovery evidence and pending milestones are maintained in [docs/](docs/README.md).

- [Master plan and architecture](docs/master-plan-v22.md)
- [Historical mainnet deployment roadmap v56](docs/mainnet-deployment-roadmap-v56.md) (current execution order is in handoff v25)
- [Phase 1 contract assembly v8](docs/phase1-contract-assembly-v8.md) — historical build and component qualification evidence; election work retired from launch
- [Infrastructure research and cost estimates](docs/research-v1.md)
- [Verified benchmark history, v1–v6](docs/benchmarks-v1.md)
- [Multi-provider RPC and Cloudflare design](docs/rpc-architecture-v1.md)
- [RPC qualification results](docs/rpc-qualification-v1.md)
- [Cloudflare testnet endpoint](docs/cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](docs/testnet-preflight-v2.md)
- [Active testnet deployment v2](docs/testnet-deployment-v2.json)
- [Active testnet chain info v2](node/chain-info-v2.json)
- [Active observer configuration v2](node/observer-v2.json)
- [Single-sequencer qualification overlay v2](node/sequencer-v2.json)
- [Launch design v39](docs/yield-bridge-v39.md)
- [Launch configuration v99](bridge/config-v99.json)
- [v37-derived production deployment runner (no live WETH smoke deposit)](bridge/deploy-mainnet-v2.js)
- [Production infrastructure v4](docs/production-infrastructure-v4.md)
- [Candidate RPC configuration](docs/parent-rpc-v2.yaml)

## Historical milestone record (not a new task list)

Use the launch handoff for current outstanding work. Older phase counts, pending statements and plans below are historical evidence and must not reopen accepted or retired tasks.

Six of nine qualification stages completed: local baseline, resource measurement, constrained startup, isolated L3, empty-database recovery and controlled sequencer replacement. The isolated development L3 passed a brief idle/transfer test with 256 MiB and 0.1 vCPU. Published-state recovery passed locally and on the public testnet; controlled replacement was qualified locally.

Stage 0.0.7: local eRPC fallback, batch publication and native replay verified; read-only public parent probes passed within scope. Private BlockPI/other account qualification, archive state availability and quota measurement remain open. Authenticated provider setup is explicitly deferred by user.

Stage 0.0.8: permanent testnet RPC edge verified offline; origin not connected. Stage 0.0.9: Active testnet v2: chain ID 7733 on Arbitrum Sepolia, parent deployment block 333243714, rollup 0x5ae53523bf38044375de1be2d97bbcbe1fc79790, 0.01 WETH initial validator bond. Mainnet ID 7333 on Arbitrum One: rollup deployed, canonical RPC live, native funding complete; see current production status below. Original Sepolia v1 and 7333 v3 are historical. Current testnet deployment is parent-finalized as of finalized block 333244023. Paced Tenderly RPC qualification and short no-wallet Watchtower startup passed ([run 46071346350](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46071346350)). Authenticated signing, batch publication and independent replay subsequently passed in [run 46087750119](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119). Active staking, live origin and persistent hosting remain pending.

Local development chain ID 333333 unchanged. **Testnet chain ID 7733** (Arbitrum Sepolia; v2 deployed). **Mainnet chain ID 7333** (Arbitrum One rollup deployed; canonical mainnet RPC live; 10,000 native CYD credit verified; parent bridge 10/10 complete; child bridge 1/19 included).

[Benchmark workflow](.github/workflows/nitro-benchmark.yml)

## Public testnet sequencing qualification (historical record)

**Current result:** [run 46087750119](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119) passed authenticated signing, batch publication and independent replay. The earlier pending statements below are historical, not outstanding requirements.

As of 2026-11-28 00:02 UTC, the active 7733 rollup has a dedicated batch poster, signer 2 (`0xbf1fab164d8ae70e7f62580bb7dccd6dd25aa968`). Authorization and funding were confirmed by depth and direct state reads; the existing poster remains authorized. Blockchain Operations Hub v35 is deployed (version `ca54ceaa-0bd2-4190-8fd3-a691d5b6b2ac`). It accepts Nitro's redundant EIP-1559 gasPrice when equal to maxFeePerGas, preserves existing authorization, and exposes the dedicated certificate-authenticated endpoint at `https://nitro-signer.curveyield.org/api/v1/nitro/testnet-signer`. DNS and the exact Worker route are verified. This earlier observation was superseded by successful run 46087750119 and the subsequent cross-run handoff.

| Operation | Parent block | Receipt | Test ETH value | Actual fee (wei) |
|---|---:|---|---:|---:|
| [Authorize signer 2](https://sepolia.arbiscan.io/tx/0x06a03533b83a7ebd9a5707e1e52e87f04bc1111b553bcb80af87778b1225f72a) | 333271165 | Success | 0 | 2775120000000 |
| [Fund signer 2](https://sepolia.arbiscan.io/tx/0xd1409614c8475b7e30a4da64c302fc0386efa19b6507f7817527463dcb9e00da) | 333271222 | Success | 0.001 | 698840000000 |
| [Initial native deposit](https://sepolia.arbiscan.io/tx/0xbf685fdbcb4d5b1aafd79a4b49b3c93e3798f6c210d9a990e1a6dd7a274e9b21) | 333271280 | Success | 0.00001 | 2109560000000 |

Signer 2 balance is 0.001 test ETH. Delayed-message count increased from 1 to 2; batch count remains 1. At verification the parent safe and finalized blocks were 333269028 and 333268038 respectively, below the deposit block. Do not duplicate the deposit. Historical rollups and temporary operators remain untouched.

Use [sequencer-v2.json](node/sequencer-v2.json) with observer-v2.json. It includes the dedicated signer URL and address, one pending transaction, calldata-only batch posting and the existing one-request-per-second parent pacer. Posting is disabled until the authenticated runtime is ready. The 30s delay and single-instance coordinator override are for bounded qualification only; retain normal merge finality. The existing per-transaction gas ceiling is 0.001 test ETH.

Active v2 genesis verified from the successful Watchtower run: hash `0x536a8c2d185c200629f6e1fa367daae8cc75992536c7d2bbe148e602d37c547c`, state root `0x6cc4e553accc4903d45f8e5b6b724481229dcf54e16c538c9b44787dc0332138`. The v2 overlay option names match pinned Nitro v3.12.4 source; subsequent live qualification and cross-run handoff passed as recorded in the launch handoff.

Outstanding: Cloudflare client-certificate issuance/hostname association, the Worker secret `NITRO_TESTNET_CLIENT_CERT_SHA256`, and secure mounting of the client certificate/private key on the node. The existing connector has no certificate-management action; no certificate has been provisioned or fingerprint verified. Do not export wallet keys, bypass authentication, or use signer 2 concurrently for unrelated transactions. Once authenticated signing is verified, adapt the existing bounded benchmark workflow, enable posting for the qualified runtime, wait for parent safety, verify publication and independently replay state at the same height. No new workflow run, batch publication, active staking, or live node origin has been claimed.

## Yield Bridge

Use the pinned Apache-2.0 native Arbitrum Yield Bridge integration at `bridge/upstream`. Initialize the source with `git submodule update --init --recursive bridge/upstream`. Configuration and design are versioned; no token bridge deployment or strategy allocation is yet claimed.

Yield-bearing parent WETH is required. Planned mainnet uses CurveYield (CYD), a standard mintable native gas token with a permanent one-billion-token issuance cap. Initial fee pricing is owner-adjustable, later sourced from an ETH/CYD pool; existing testnet remains ETH-based. The standard wrapped-native token is wCYD; the supplied XToken share representation is CurveYield Vault (wCYDx), backed by wCYD. ERC-4626 native backing integration remains pending.

Tradable token design requires an immediate-transfer tax and public delayed untaxed settlement; native fee token must remain Nitro-compatible. Planned mainnet minimum execution gas price: 3,000 gwei CYD, with unchanged 35% treasury, 35% permanent freezer, 10% operating costs and 20% authorized sequencer rewards, and separate dynamic parent data-cost recovery. The upstream fee distributor and existing freezer settlement contract compile. Actual CYD fee routing, exact allocation and canonical withdrawal initiation passed ([run 46181345060](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46181345060)); actual CYD finalized parent receipt is blocked by the observed validator genesis block lookup mismatch ([run 46181674503](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46181674503)). Actual freezer settlement, revenue allocation via a simple fee router, buy-and-freeze routes and cross-chain reporting are deferred until after deployment by user directive; none is a launch gate. Preserve the approved economic policy and existing evidence. No temporary recipients selected. Private authorized BoLD validator functionality remains in scope. Public validator integration and further disposable-parent qualification are discontinued. Initial startup infrastructure is the immediate priority: finite overlapping GitHub Actions node runs against the actual deployed chain, not permanent hosting. Dispatch successors at 270 minutes and target handover by 300 minutes of each running job; missing the target does not terminate the campaign. Measure actual synchronization and handover to inform future timing. Mainnet startup is active in the existing handoff workflow (run 46444630217); permanent hosting remains deferred. Permanent infrastructure is deferred until sustained operation.

**Mainnet launch policy v39:** Standard operator-authorized upstream Nitro sequencing; no public sequencer admission, bonded sequencer requirement, Drand, Symbiotic, leader election, election epoch or sequencer slashing. Retain the one-second maximum execution block rate, native delayed inbox, parent batch publication and BoLD validator. Do not apply the experimental election patches. Historical code and evidence remain preserved. Continue yield-bearing bridge and remaining standard mainnet integration.

Permanent freezer v35: one existing wCYDx feeRecipient configured to the local freezer for all transferred taxes; 0.125% transfer tax and burn caps, 3.5% total withdrawal fee cap with equal actual burn/transfer split, withdrawal whitelist based on current share-holding wallet at execution; home MegaFreezer and LayerZero reporting; 0.5% of all returned CYD staking collateral goes to the home MegaFreezer; vault and net LayerZero bridge revenue buy-and-freeze; cross-chain productive wCYDx liquidity network direction; implementation pending.


**Production status:** The owner accepts successful integrated Nitro simulation [v37](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46269331363) as the functional baseline; the owner-requested [deployment-only native replay v49](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46397477701) also passed without the WETH deposit; no further emulator or gas-comparison qualification is required. Both distinct GitHub operator credentials are verified. CYD, pricer, mint, pricer ownership, factory allowance and mainnet rollup creation are confirmed. Rollup: `0xac3ec15201a21feed4600424ffa36531ac29a9b0`; [successful creation receipt](https://arbiscan.io/tx/0xabb7581e7f5bb52df572ceeb6e1860cbb3dba8af935dc907ee7a15256d8e865b). Native CYD funding is complete. All ten parent direct yield-bearing bridge operations are verified (15/15 parent configuration checks passed); child ProxyAdmin is included and verified at block 12. The next child transaction, UpgradeExecutor creation at nonce 1, was prepared but blocked by OpenAI platform safety checks before signing or broadcast. At 2026-11-30 15:50:54 UTC, parent signer balance was 0.00005141597148 ETH (pending nonce 17), child signer balance was 9,999.9102737134 CYD (pending nonce 1), and chain 7333 RPC was healthy at block 12. See [handoff v25](docs/launch-handoff-v25.md) and [config v99](bridge/config-v99.json) for the durable receipts and pending operation. No repeated rollup creation, funding or accepted deployment operations. The complete cross-chain bridge is not operational.
