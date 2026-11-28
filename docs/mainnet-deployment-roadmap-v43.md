# CurveYield Chain — Mainnet deployment roadmap v43

Status: 2026-11-28. Sequential implementation plan from the v36 authorized-sequencer launch design to mainnet deployment. This plan does not itself authorize new spending, testing, or production transactions.

## Current position

- Completed: architecture and launch economics; upstream source selection; basic public testnet deployment; authenticated signing and batch publication; independent published-state recovery.
- Outstanding: mainnet-specific contracts, yield-bearing bridge, persistent hosting and public RPC, full-stack qualification, mainnet deployment.

The existing ETH-based testnet (7733, Arbitrum Sepolia) establishes baseline Nitro operation. [Qualification workflow v28](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119) succeeded, including authenticated signing, batch publication and independent replay. This is not evidence of CYD-based mainnet operation, active validator participation or persistent hosting. Do not repeat completed baseline work unnecessarily.

Controlling launch requirements: [design v37](yield-bridge-v37.md) and [configuration v61](../bridge/config-v61.json). Historical research and qualification evidence remain in the [master plan](master-plan-v22.md) and associated records.

## Launch scope amendment

By user directive, revenue allocation via a simple fee router, buy-and-freeze swap routing, actual CYD freezer deployment and settlement, and cross-chain reporting are post-deployment features. They and their qualification are not mainnet deployment prerequisites. Preserve approved percentages and existing implementation/evidence. No temporary recipients or alternate custody arrangements are authorized. Core validator functionality and ordinary canonical withdrawals remain in scope independently of freezer settlement.

## Phase 1 — Assemble the smart contract suite

Reuse selected upstream contracts wherever possible.

| Component | Remaining work |
|---|---|
| CYD | Assemble standard capped, mintable ERC-20 |
| wCYD | Reuse canonical WETH9 with metadata changes |
| wCYDx | Updated caps, equal withdrawal split, shared recipient and holder whitelist implemented; compilation and six provisional Arbitrum One fork tests passed. [Local wrapped-native vault and immutable custody integration passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46159501826); actual CYD deployment pending; freezer-dependent recipient activation deferred |
| Gas fee pricer | Unchanged adjustable pricer: [3 parent-fork checks passed using exact production artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46163582525). [Real local native reimbursement passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46159169727) at constant unit rate. Production adjustable pricer installation, owner and launch rate remain pending |
| Collateral | 0.5% actual payout fee implemented; BoLD passed three provisional parent-fork tests; final validator deployment configuration and native-chain integration remain |
| Yield bridge | Pinned factory and gateway compiled; [13 parent-side gateway tests passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46154879429). [Ten local Nitro runtime tests passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46161585039), including canonical WETH route, underlying redemption and native fee-token deposit/withdrawal; both exported deployment functions executed successfully and passed strict TypeScript checks; CLI file output and explorer publication not exercised; production CYD/WETH deployment/configuration remains pending |
| Fee distribution | Upstream RewardDistributor (5,747 runtime bytes) and existing NativeFeeFreezerSettlement (424 runtime bytes) compiled in [run 46157484916](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46157484916); local administrative fixture failed before end-to-end allocation. Preserve 35/35/10/20 and separate parent reimbursement. [Canonical freezer receipt passed locally](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46160902848); [Funded native payout and canonical freezer allocation passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46164790829), with exact 35/35/10/20 balances and 9999 wei retained rounding remainder. [Actual CYD execution-fee routing, unused-gas accounting, exact distribution and canonical withdrawal initiation passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46181345060). Actual CYD finalized freezer receipt deferred until after deployment; prior canonical fixture-token receipt retained. No production settlement confirmed |
| Permanent freezer | Local and home contracts compiled; four provisional parent-fork tests passed. Local native and share custody/valuation and finalized canonical parent receipt passed; Arbitrum One LayerZero EndpointV2 verified on-chain (EID 30110). CurveYield 7333 is not listed in the supported-chain directory; child endpoint, pathway, actual freezer deployment and cross-chain delivery deferred until after deployment |

Compile through GitHub, obtain deployment artifacts, and verify ABI compatibility across the suite. Reuse existing compilation infrastructure where compatible; preserve upstream source pins and licenses.

**Deliverable:** compiled contract package v2 (396 files; 380 bridge JSON files), with the production-profile pricer recovered and verified in [run 46162954936](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46162954936). All extracted artifact checksums verified. Actual CYD fee allocation is qualified locally in run 46181345060; the identical packaged production pricer subsequently passed three fork scenarios in run 46163582525; production child installation remains pending.

## Phase 2 — Standard authorized Nitro sequencing

Public/permissionless sequencing removed by user directive. Use the pinned upstream Nitro baseline without experimental election patches. Configure a designated operator and owner-authorized batch poster using existing Nitro roles. Keep parent batch publication, delayed inbox and BoLD; no election, sequencer bonding, beacon or slashing work. Existing testnet baseline qualification is accepted and need not be repeated. Mainnet-equivalent runtime qualification remains in Phase 4/5.

## Phase 3 — Integrate the yield-bearing bridge

| Functionality | Required outcome |
|---|---|
| CYD bridging | Parent CYD becomes native child CYD |
| WETH bridging | Yield-bearing WETH representation |
| ERC-20 bridging | Compatible yield-bearing gateways; [six- and eight-decimal fixture round trips passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46167482263). Actual USDC, USDT0 and WBTC activation remains pending |
| Yield collection | [Nine upstream MasterVault surplus accounting checks passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46166329317); 100% realized surplus to configured beneficiary, including partial collection under illiquidity. Production revenue allocation and designated buy-and-freeze deferred until after deployment |
| LayerZero bridge fees | Post-deployment: designated net protocol fee revenue used to purchase and freeze CYD, separately from actual bridging costs |
| Productive liquidity network | Cross-chain wCYDx arbitrage-oriented pools; eligible protocol-owned realized fees and returns feed CYD value accrual; pool selection and allocation pending |
| Withdrawals | Correct canonical settlement and asset redemption |
| Strategy management | Initially 100% idle collateral |

Additional investment strategies can be activated later and need not delay initial chain deployment.

**Deliverable:** integrated token bridge and gas-token architecture.

## Phase 4 — Deploy the full-stack test environment

Preserve the existing ETH-based testnet. Establish a separate qualification environment representing the actual CYD mainnet architecture: custom gas token, authorized sequencing and batch posting, fee distribution, yield bridge and active validator functionality.

Reuse the [existing Nitro benchmark workflow](../.github/workflows/nitro-benchmark.yml) wherever practical.

**Progress:** [Actual CYD core genesis passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46169239831) on a disposable local Arbitrum parent (412346), child 333334, ArbOS 51. On-chain native/stake token and adjustable pricer assignments verified. Upstream unmodified BoLD templates used. [Actual CYD child startup and native deposit passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46170140361): exact 10 CYD parent debit, bridge collateral credit and native child credit at block 10. [Actual CYD transfer, parent batch publication and independent state reconstruction passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46170873147), matching roots, receipts and balances from an empty observer database. [Adjustable CYD pricing and actual native reimbursement passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46171636373) at 2 and 0.5 CYD/ETH; exact reported gas-price conversion and positive native collector balance changes verified. [Actual CYD execution-fee routing and allocation passed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46181345060): both fee accounts point to the distributor, parent charges remain separate and all four allocations match exactly. Canonical withdrawal initiation passed; [Actual CYD finalization attempt failed](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46181674503) because the standard validator queried genesis assertion block 1053 although the parent deployment receipt was at block 213 (`block range extends beyond current head block`). Pinned upstream Nitro uses rollupDeploymentBlock for zero-hash genesis; pinned RollupAdminLogic initializes that field using block.number rather than Arbitrum parent L2 block coordinate. Retain this diagnostic for core validator integration; actual CYD freezer finalization and its specific qualification are deferred until after deployment. No forced confirmation or production changes. Prior actual CYD routing and fixture-token settlement evidence are preserved. Custom BoLD integration and full-stack qualification remain pending.

**Deliverable:** functional mainnet-equivalent test environment.

## Phase 5 — Complete security and operational qualification

| Qualification area | Required evidence |
|---|---|
| Authorized sequencing | Standard authorized operator produces and publishes blocks; independent observer replays canonical state |
| Collateral | Correct retained BoLD collateral accounting; preserve 0.5% fee policy, with actual freezer-directed payout activation deferred |
| Rewards | Actual CYD local 35/35/10/20 distribution evidence accepted; production allocation and freezer settlement deferred |
| Gas token | Correct pricing and parent-cost reimbursement |
| Permanent freezer | Post-deployment: actual custody deployment, settlement, reporting and valuation qualification; existing evidence retained |
| Bridge | Correct deposits, withdrawals and supply accounting |
| Validator | Active staking and dispute participation |
| Recovery | Independent reconstruction of published chain state |
| Resource usage | Measured CPU, RAM, storage and bandwidth |
| Operating costs | Measured idle and transaction-related parent costs |

Run authorized simulations and security qualification, diagnose and repair failures, rerun, and verify evidence before advancing. The upstream adjustable fee pricer is an unaudited implementation requiring qualification.

**Deliverable:** verified production candidate with reproducible evidence.

## Phase 6 — Establish production infrastructure

May progress alongside contract development and integration.

- Persistent sequencer hosting.
- Independent validator and observer hosting.
- Production parent RPC configuration.
- Secure production signing credentials.
- Permanent mainnet Cloudflare RPC endpoint.
- Monitoring and native recovery procedures.

Persistent hosting remains unresolved. [Custom-gas idle benchmark](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46164364772) passed 13 samples over 133 seconds using Nitro v3.12.4. Child RSS 111.3–115.6 MiB, PSS 75.9–80.2 MiB, average 0.069 vCPU, child home directory 284 MiB; no swap or OOM. Whole development bundle sampled 315.1–404.3 MiB. These are local idle measurements using development validation shortcuts and no actual CYD mainnet chain, not production minimums. Full validation, transaction load, public parent RPC, database growth and operational recovery still need qualification. The free Render and Koyeb tiers lack persistent disk support and cannot supply always-on node operation. See [Arbitrum general full-node guidance](https://docs.arbitrum.io/run-a-node/start-here).

**Deliverable:** operational production infrastructure.

## Phase 7 — Mainnet deployment

After preceding dependencies are satisfied and production deployment is authorized:

1. Finalize deployment addresses, ownership, initial CYD issuance, fee settings and validator bond amounts.
2. Calculate deployment funding requirements and simulate the complete deployment.
3. Deploy CYD and required core parent-chain contracts on Arbitrum One (42161).
4. Create CurveYield mainnet, chain ID **7333**.
5. Configure the designated Nitro sequencing operator and owner-authorized batch poster.
6. Start the authorized sequencer, batch poster and validator.
7. Deploy wCYD, wCYDx and yield-bearing bridge components.
8. Verify deployed contracts, ownership, balances, configuration and canonical state.
9. Connect the permanent public RPC and verify end-to-end operation.

**Deliverable:** verified mainnet deployment and functioning public RPC.

## Critical path and execution order

Phase 1 and Phase 3 assembly → Phase 4 (including standard Phase 2 sequencing configuration) → Phase 5. Phase 6 can progress alongside engineering; both qualification and infrastructure must be ready before Phase 7. Preserve existing work and verify each phase's deliverable against its authoritative evidence. Use existing mechanisms before adding new ones. Monitor authorized GitHub workflow runs through completion and repair failures before proceeding.

Preserve accepted bridge, pricing and actual CYD fee-routing evidence. Retain the validator genesis lookup diagnostic for core validator qualification. Actual CYD freezer receipt is deferred until after deployment and is not a launch gate. Continue remaining production configuration without repeating accepted routing, pricing or bridge work. Mainnet-specific deployment parameters remain unset in the v61 configuration. Canonical parent WETH is verified. USDC and USDT0 parent addresses, metadata and implementation ERC-20 ABIs verified; WBTC metadata and resolved StandardArbERC20 implementation ABI verified. All remain unactivated; real asset integration remains pending. This roadmap does not claim implementation, qualification, or deployment completion.

**Current Phase 1 status:** selected base components compiled; historical evidence in [assembly record v8](phase1-contract-assembly-v8.md). Preserve successful token, freezer, BoLD and pricer work. Election/Symbiotic/Quicknet qualification and experimental patched native builds are historical only and no longer launch dependencies. The selected upstream fee distributor removes election dependencies; actual CYD routing, payout and withdrawal initiation passed; production adjustable pricer installation and rate, production CYD/WETH bridge configuration and core child-chain qualification remain outstanding. Actual CYD freezer deployment/receipt, revenue allocation, buy-and-freeze and cross-chain reporting are deferred until after deployment. Existing testnet unchanged. No mainnet deployment.
