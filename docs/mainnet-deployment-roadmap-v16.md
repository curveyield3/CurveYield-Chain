# CurveYield Chain — Mainnet deployment roadmap v16

Status: 2026-11-28. Sequential implementation plan from the v35 launch design (v24 sequencer baseline with permanent-freezer amendment) to mainnet deployment. This plan does not itself authorize new spending, testing, or production transactions.

## Current position

- Completed: architecture and launch economics; upstream source selection; basic public testnet deployment; authenticated signing and batch publication; independent published-state recovery.
- Outstanding: mainnet-specific contracts, permissionless sequencing, yield-bearing bridge, persistent hosting and public RPC, full-stack qualification, mainnet deployment.

The existing ETH-based testnet (7733, Arbitrum Sepolia) establishes baseline Nitro operation. [Qualification workflow v28](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119) succeeded, including authenticated signing, batch publication and independent replay. This is not evidence of CYD-based permissionless sequencing, active validator participation or persistent hosting. Do not repeat completed baseline work unnecessarily.

Controlling launch requirements: [design v35](yield-bridge-v35.md) and [configuration v35](../bridge/config-v35.json). Historical research and qualification evidence remain in the [master plan](master-plan-v22.md) and associated records.

## Phase 1 — Assemble the smart contract suite

Reuse selected upstream contracts wherever possible.

| Component | Remaining work |
|---|---|
| CYD | Assemble standard capped, mintable ERC-20 |
| wCYD | Reuse canonical WETH9 with metadata changes |
| wCYDx | Updated caps, equal withdrawal split, shared recipient and holder whitelist implemented; compilation and six provisional Arbitrum One fork tests passed. Actual freezer and CYD-chain integration qualification pending |
| Gas fee pricer | Reuse Arbitrum's adjustable exchange-rate pricer |
| Randomness | QuicknetRegistry compiled; upstream table test passed (two relevant beacon vectors). Canonical encoding and election integration remain to qualify |
| Collateral | 0.5% actual payout fee implemented; Symbiotic and BoLD each passed three provisional parent-fork tests; final deployment configuration and native-chain integration remain |
| Yield bridge | Assemble compatible upstream factory and gateway contracts |
| Fee distribution | Implement exact 35/35/10/20 treasury/freezer/operations/sequencer revenue attribution |
| Permanent freezer | Local and home contracts compiled; four provisional parent-fork tests passed. Actual cross-chain delivery, backing mappings and child endpoint remain to qualify |

Compile through GitHub, obtain deployment artifacts, and verify ABI compatibility across the suite. Reuse existing compilation infrastructure where compatible; preserve upstream source pins and licenses.

**Deliverable:** compiled, deployment-ready smart contract package, with qualification still required before production.

## Phase 2 — Implement permissionless sequencing

Integrate Symbiotic eligible bonded operators and verified Drand Quicknet randomness with Ethereum-derived stake-weighted selection of 32 scheduled sequencer slots. Adapt Nitro's existing coordination and handover machinery; ensure independently verifiable elected leadership and canonical continuity at feed and parent batch acceptance, preserving Arbitrum settlement and BoLD.

Required functionality: permissionless registration, deterministic elections, safe sequencer rotation, verifiable misconduct penalties, and accurate reward attribution. A modified Redis priority list alone is not sufficient to enforce canonical elected leadership.

**Deliverable:** custom Nitro build supporting the finalized sequencing specification.

## Phase 3 — Integrate the yield-bearing bridge

| Functionality | Required outcome |
|---|---|
| CYD bridging | Parent CYD becomes native child CYD |
| WETH bridging | Yield-bearing WETH representation |
| ERC-20 bridging | Compatible yield-bearing gateways |
| Yield collection | Surplus directed to CurveYield treasury; designated realized protocol vault revenue used to purchase and freeze CYD |
| LayerZero bridge fees | Designated net protocol fee revenue used to purchase and freeze CYD, separately from actual bridging costs |
| Productive liquidity network | Cross-chain wCYDx arbitrage-oriented pools; eligible protocol-owned realized fees and returns feed CYD value accrual; pool selection and allocation pending |
| Withdrawals | Correct canonical settlement and asset redemption |
| Strategy management | Initially 100% idle collateral |

Additional investment strategies can be activated later and need not delay initial chain deployment.

**Deliverable:** integrated token bridge and gas-token architecture.

## Phase 4 — Deploy the full-stack test environment

Preserve the existing ETH-based testnet. Establish a separate qualification environment representing the actual CYD mainnet architecture: custom gas token, multiple bonded sequencers, randomness verification, fee distribution, yield bridge and active validator functionality.

Reuse the [existing Nitro benchmark workflow](../.github/workflows/nitro-benchmark.yml) wherever practical.

**Deliverable:** functional mainnet-equivalent test environment.

## Phase 5 — Complete security and operational qualification

| Qualification area | Required evidence |
|---|---|
| Sequencer elections | Independent nodes derive identical schedules |
| Operator rotation | Safe handover within 12-second slots |
| Collateral | Correct bonding, withdrawal and delegation accounting; single 0.5% freezer fee at actual payout across all CYD staking exits |
| Slashing | Valid evidence accepted; invalid evidence rejected |
| Rewards | Accurate 35/35/10/20 distribution and irrevocable parent-chain freezer settlement |
| Gas token | Correct pricing and parent-cost reimbursement |
| Permanent freezer | Irrevocable CYD/share custody, correct share conversion, authenticated nonduplicated remote snapshots, finalized parent receipts, accurate supply and valuation reads |
| Bridge | Correct deposits, withdrawals and supply accounting |
| Validator | Active staking and dispute participation |
| Recovery | Independent reconstruction of published chain state |
| Resource usage | Measured CPU, RAM, storage and bandwidth |
| Operating costs | Measured idle and transaction-related parent costs |

Run authorized simulations and security qualification, diagnose and repair failures, rerun, and verify evidence before advancing. The upstream Quicknet verifier and adjustable fee pricer are unaudited implementations requiring particular qualification.

**Deliverable:** verified production candidate with reproducible evidence.

## Phase 6 — Establish production infrastructure

May progress alongside contract development and integration.

- Persistent sequencer hosting.
- Independent validator and observer hosting.
- Production parent RPC configuration.
- Secure production signing credentials.
- Permanent mainnet Cloudflare RPC endpoint.
- Monitoring and native recovery procedures.

Persistent hosting remains unresolved. Measure the resource requirements of the completed permissionless stack; earlier lightweight observer measurements do not establish production requirements.

**Deliverable:** operational production infrastructure.

## Phase 7 — Mainnet deployment

After preceding dependencies are satisfied and production deployment is authorized:

1. Finalize deployment addresses, ownership, initial CYD issuance, fee settings and validator bond amounts.
2. Calculate deployment funding requirements and simulate the complete deployment.
3. Deploy CYD, home MegaFreezer and required parent-chain contracts on Arbitrum One (42161).
4. Create CurveYield mainnet, chain ID **7333**.
5. Initialize sequencer collateral and election infrastructure.
6. Start sequencers, batch poster and validator.
7. Deploy wCYD, wCYDx and yield-bearing bridge components.
8. Verify deployed contracts, ownership, balances, configuration and canonical state.
9. Connect the permanent public RPC and verify end-to-end operation.

**Deliverable:** verified mainnet deployment and functioning public RPC.

## Critical path and execution order

Phase 1 → Phases 2 and 3 (parallel where dependencies permit) → Phase 4 → Phase 5. Phase 6 can progress alongside engineering; both qualification and infrastructure must be ready before Phase 7. Preserve existing work and verify each phase's deliverable against its authoritative evidence. Use existing mechanisms before adding new ones. Monitor authorized GitHub workflow runs through completion and repair failures before proceeding.

The largest outstanding engineering task is permissionless sequencer integration, followed by full-stack qualification. Mainnet-specific deployment parameters remain unset in the v35 configuration. This roadmap does not claim implementation, qualification, or deployment completion.

**Current Phase 1 status:** selected base components compiled; see [assembly record v7](phase1-contract-assembly-v7.md). Six wCYDx, five freezer, three Symbiotic, three BoLD, one Quicknet table test and three pricer tests passed (21 reported tests). Native 35/35/10/20 fee attribution requires canonical producing-sequencer identity and runtime enforcement; implementation remains outstanding. Remaining randomness security/integration, actual child pricer reimbursement, bridge, revenue buy-and-freeze and full child-chain qualification remain outstanding. Existing testnet unchanged; Phase 1 remains open.


**Sequencing progress:** patch v8 includes canonical delayed schedule storage, immutable genesis configuration, shared replay intake and local wallet signing. Seven isolated Go test groups have passed; full replay and native builds are not yet qualified. Parent publisher verification, actual producer reward settlement and reorg/handover qualification are outstanding. See assembly record v7 for the exact workflow evidence. The phase order and production deployment authorization are unchanged.
