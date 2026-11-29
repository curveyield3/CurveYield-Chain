# CurveYield Chain — Mainnet deployment roadmap v56

Status: 2026-11-28. Production-first implementation plan from the v38 private-validation launch design to mainnet deployment. This plan does not itself authorize new spending, testing, or production transactions.

## Current position

- Completed: architecture and launch economics; upstream source selection; basic public testnet deployment; authenticated signing and batch publication; independent published-state recovery.
- Outstanding: mainnet-specific deployment, yield-bearing bridge configuration, bounded real-chain startup/handover testing, public RPC origin and later permanent hosting.

The existing ETH-based testnet (7733, Arbitrum Sepolia) establishes baseline Nitro operation. [Qualification workflow v28](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46087750119) succeeded, including authenticated signing, batch publication and independent replay. This is not evidence of CYD-based mainnet operation, active validator participation or persistent hosting. Do not repeat completed baseline work unnecessarily.

Controlling launch requirements: [design v39](yield-bridge-v39.md) and [configuration v69](../bridge/config-v74.json). Historical research and qualification evidence remain in the [master plan](master-plan-v22.md) and associated records.

## Launch scope amendment

Private-only BoLD validation using existing allowlist; no public validator admission or public validator integration work. Stop further disposable-parent qualification. Previously accepted evidence is retained; operational checks use real deployment on Arbitrum One. Start production infrastructure immediately. Private validation does not waive ordinary canonical confirmation, withdrawal or challenge semantics.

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

Public/permissionless sequencing removed by user directive. Use the pinned upstream Nitro baseline without experimental election patches. Configure a designated operator and owner-authorized batch poster using existing Nitro roles. Keep parent batch publication, delayed inbox and BoLD; no election, sequencer bonding, beacon or slashing work. Existing testnet baseline qualification is accepted and need not be repeated. No further disposable-parent runtime qualification required before deployment.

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

## Phases 4–5 — Historical qualification and real-chain operational verification

The prior disposable-parent and public integration qualification program is discontinued by user directive. Its evidence, including the observed genesis assertion block-coordinate issue, is retained in [roadmap v43](mainnet-deployment-roadmap-v43.md) and configuration v69. Do not start further fake-parent runs or public validator qualification. Verify real Arbitrum One deployment addresses, chain configuration, canonical parent publication and private validator assertion progress using actual deployed state. Preserve normal BoLD confirmation and challenge functionality; do not force assertions or bypass validation. Production monitoring, restart/recovery and actual canonical bridge availability remain operational requirements, not requests for more simulated environments.

## Phase 6 — Initial startup infrastructure and later permanent hosting

Immediate priority; not contingent on the discontinued qualification program. See [production infrastructure v4](production-infrastructure-v4.md).

- Initial bounded GitHub Actions startup: alternating overlapping workflow nodes, each with its own database; exactly one active sequencer and exclusive signer authority. Dispatch the successor at minute 270 of each running job; target handover by minute 300 (30-minute target including queue/startup). Continue synchronization and incumbent operation beyond the target within the hosted job limit; if the incumbent exits before readiness, continue synchronization and resume safely. Measure actual queue, startup, sync, handover and downtime to inform dispatch timing. No automatic campaign termination for missing the target, no concurrent active signing, and no successor on the final planned run. Permanent hosting is a later requirement for sustained operation, not a prerequisite to startup testing.
- Private authorized validator operation and observer/recovery capability; dedicated host separation can be introduced when resources permit.
- Production parent RPC configuration.
- Secure production signing credentials.
- Permanent mainnet Cloudflare RPC endpoint.
- Monitoring and native recovery procedures.

Persistent hosting remains unresolved. [Custom-gas idle benchmark](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46164364772) passed 13 samples over 133 seconds using Nitro v3.12.4. Child RSS 111.3–115.6 MiB, PSS 75.9–80.2 MiB, average 0.069 vCPU, child home directory 284 MiB; no swap or OOM. Whole development bundle sampled 315.1–404.3 MiB. These are local idle measurements using development validation shortcuts and no actual CYD mainnet chain, not production minimums. These limits are historical; verify real resource use and operational health on actual infrastructure rather than repeat fake-parent tests. The free Render and Koyeb tiers lack persistent disk support and cannot supply always-on node operation. See [Arbitrum general full-node guidance](https://docs.arbitrum.io/run-a-node/start-here).

**Deliverable:** bounded real-chain startup and handover evidence; separately provision permanent infrastructure for sustained operation.

## Phase 7 — Mainnet deployment

After actual deployment parameters and initial startup infrastructure are available and production deployment is authorized (permanent hosting is not a prerequisite to the bounded startup campaign):

1. Finalize deployment addresses, ownership, initial CYD issuance, fee settings and validator bond amounts.
2. Calculate deployment funding requirements and check actual Arbitrum One state and deployment parameters.
3. Deploy CYD and required core parent-chain contracts on Arbitrum One (42161).
4. Create CurveYield mainnet, chain ID **7333**.
5. Configure the designated Nitro sequencing operator and owner-authorized batch poster.
6. Start the authorized sequencer, batch poster and private allowlisted validator.
7. Deploy wCYD, wCYDx and yield-bearing bridge components.
8. Verify deployed contracts, ownership, balances, configuration and canonical state.
9. Connect the permanent public RPC and verify end-to-end operation.

**Deliverable:** verified mainnet deployment and functioning public RPC.

## Critical path and execution order

Initial startup infrastructure (Phase 6) now takes priority using bounded alternating GitHub Actions nodes. Retain existing assembly and bridge artifacts. Permanent hosting is deferred until sustained operation. Proceed to authorized Phase 7 deployment and verify real-chain operation. Phases 4–5 disposable-parent/public-validator qualification is no longer a launch gate. Preserve historical evidence and use existing mechanisms.

Preserve accepted bridge, pricing and actual CYD fee-routing evidence. Retain the validator genesis lookup diagnostic for real-chain operation; do not initiate another disposable-parent qualification. Actual CYD freezer receipt is deferred until after deployment and is not a launch gate. Continue remaining production configuration without repeating accepted routing, pricing or bridge work. Mainnet-specific deployment parameters remain unset in the v65 configuration. Canonical parent WETH is verified. USDC and USDT0 parent addresses, metadata and implementation ERC-20 ABIs verified; WBTC metadata and resolved StandardArbERC20 implementation ABI verified. All remain unactivated; real asset integration remains pending. This roadmap does not claim implementation, qualification, or deployment completion.

**Current Phase 1 status:** selected base components compiled; historical evidence in [assembly record v8](phase1-contract-assembly-v8.md). Preserve successful token, freezer, BoLD and pricer work. Election/Symbiotic/Quicknet qualification and experimental patched native builds are historical only and no longer launch dependencies. The selected upstream fee distributor removes election dependencies; actual CYD routing, payout and withdrawal initiation passed; production adjustable pricer installation and rate, production CYD/WETH bridge configuration and actual operational startup remain outstanding. Actual CYD freezer deployment/receipt, revenue allocation, buy-and-freeze and cross-chain reporting are deferred until after deployment. Existing testnet unchanged. No mainnet deployment.

## Production preparation update — 2026-11-29 UTC

The user directed proceeding with parameter finalization and deployment cost preparation in parallel with testnet handoff. The existing testnet driver loaded the configured signer and deposited 0.0001 ETH. Node A produced child block 4; parent batch 3 was independently confirmed. Node B independently synchronized in 152 seconds (227 seconds dispatch-to-synchronized). Release and promotion remain incomplete. Snapshot code is committed but not runtime-qualified. Preserve the current campaign; no competing active sequencer. See config v66 for run IDs and evidence.

### Mainnet configuration and cost basis

- Canonical Arbitrum One RollupCreator `0xB90e53fd945Cd28Ec4728cBfB566981dD571eB8b` is deployed and explorer-verified, with the custom-native-token/pricer and private-validator deployment arguments present in the verified ABI. Live template pointers recorded in config v66. Confirm actual template release and compatibility with selected private BoLD/Nitro configuration before choosing the deployment route; canonical templates are not evidence of custom payout logic. The documented canonical factory source is https://docs.arbitrum.io/launch-arbitrum-chain/deploy/canonical-factory-contracts.
- CYD constructor mints zero; cap 1 billion. Initial subsequent mint allocations, owner, operator signers, validator base and challenge bonds, loser-stake escrow and CYD/ETH pricer initialization remain unset. No testnet or historical unrelated governance address is silently promoted into production.
- Live Arbitrum One RPC gas price at 2026-11-29 00:18:45 UTC: 20,002,000 wei (0.020002 gwei). Historical ETH-testnet rollup creation used 7,577,375 gas; applying the current quote gives 0.00015156265475 ETH as a reference only. At this quote 10M/20M/30M gas corresponds to 0.00020002/0.00040004/0.00060006 ETH. These are arithmetic scenarios, not an actual production gas estimate or spending authorization. Exact production estimate requires deployment-specific calldata, compatible template selection, current RPC estimation, and separate retryable/operating funding. CYD stake and child execution funding are distinct from parent ETH gas.
- Production deployment sequence remains: CYD deployment, required issuance and pricer initialization, core rollup creation with actual role and stake parameters, actual parent receipts/chain-info recovery, authorized Nitro/BoLD startup, wrapped native and yield bridge deployment/configuration, real-chain operation checks. No temporary recipient, new workflow, additional disposable-parent test, or irreversible production transaction is introduced.

## User-confirmed production parameters — 2026-11-28

Initial mint 100 million CYD; owner `0x9f2B20A772246960810045905B7daccf960eE288`; base validator stake 50,000 CYD; challenge stake 10,000 CYD. Initial pricer target $0.01 per CYD. At the November 28 reference ETH/USD quote $1,646.32, this is 164,632 CYD/ETH, scaled by 1e18 for the pricer; refresh at activation. The mint recipient, operator assignments and exact challenge array layout remain to be established. Existing cap and all post-deployment scope decisions retained.

## GitHub-controlled production signer — user designation

The user provisioned `NODE_PRODUCTION_SIGNER` in `curveyield3/CurveYield-Chain`, with public address `0x67117d7fe6e8b22c5f13c658a8e3c8affeb8b321`. Use this designated signer wherever the production node infrastructure needs a GitHub-controlled key, including intended batch posting and private validator operations when compatible. The governance owner remains unchanged. Do not reuse testnet credentials or expose the secret. This record is a user-provided designation, not runtime proof of the secret's derived address or on-chain authorization. Configure and verify the actual signing roles at production startup. No funding, private key retrieval or deployment occurred.


## Production parameter finalization — v51

Controlling configuration: [v69](../bridge/config-v74.json). Owner/deployer, initial mint recipient, mint authority, pricer owner and child initial owner: `0x9f2B20A772246960810045905B7daccf960eE288`. Sequencer operator, batch poster and private validator: `0x67117d7fe6e8b22c5f13c658a8e3c8affeb8b321`, existing secret `NODE_PRODUCTION_SIGNER`. Observer read-only. Keep governance key separate; verify runtime secret address and actual authorizations at startup. Owner chosen as initial mint recipient and loser-stake escrow (SDK default for escrow).

- Chain 7333 on Arbitrum One 42161; rollup DA; Nitro v3.12.4; 1s maximum block speed. CYD 18 decimals, 1 billion cap, zero constructor issuance, 100M initial mint. Base stake 50,000 CYD; three 10,000 CYD challenge levels. SDK 0.26.0 v3.2 defaults: one big-step level, 50,400 confirmation blocks, 14,400 grace blocks, 75 minimum assertion blocks, validator AFK 0 per private whitelist policy. Parent max data size 104,857 bytes (SDK default). Selected pinned factory `0xF5962AD061A1aD6F38F340F5b267b3593cC1Cd7B`; live code and pointers checked, exact template equivalence pending.
- Approved 3,000 gwei CYD floor and $0.01 target remain; indicative rate 164,632 CYD/ETH refresh at activation. Full target pricing initialization unverified. Bridge initially idle; beneficiary/keeper and freezer-dependent activation deferred, no substitute recipient.
- Receipt-derived parent gas 71,254,245 (run 46224226348, successful parent bridge creation, incomplete child deployment). At live quote 20,030,000 wei/gas: 0.00142722252735 ETH excluding remaining configuration and operating funds. Deployer balance 0.000036490497386861 ETH; node signer zero, 2026-11-29 06:22:38 UTC. Measured-scope shortfall 0.001390732029963139 ETH.
- Live testnet handoff passed campaign 4618771003207 ([evidence](https://github.com/curveyield3/Contract-Automation/blob/handoff-evidence-4618771003207/handoff-evidence/handoff-result.json)). Redundant deployment-gas campaign restored to workflow v31; preserve historical evidence, do not rerun.

This update supersedes earlier pending-role and handoff statements. Mainnet remains undeployed. No funding, production transaction, test or workflow run authorized by this configuration update.


## Production preparation update — v52

- Live factory `0xF5962AD061A1aD6F38F340F5b267b3593cC1Cd7B` is explorer-verified; SDK v0.26.0 ABI and pinned v3.2 source agree on createRollup fields. All eight template pointers read successfully; the three principal contracts have verified source and code hashes recorded in configuration v70. All six ETH/ERC20 inbox data limits equal 104857. Exact artifact equivalence remains unverified; no custom payout template assumed.
- Resolved the enabled consensus 51.1 WASM root `0xc2c02df561d4afaf9a1d6785f70098ec3874765c638e3cb6dbe8d3c83333e14c` and exact SDK genesis tuple. Configuration v70 includes a source-bound unsigned deployment argument manifest and chain configuration; live address references and factory retryable parameters are not fabricated. Actual calldata, complete live estimates, signer derivation and production workflow adaptation remain pending.
- Live balance check: deployer 36490497386861 wei, node signer 0 wei; current gas quote 20030000 wei/gas. Historical measured parent scope 71254245 gas implies 1427222527350000 wei, shortfall 1390732029963139 wei. Child native CYD retryable funding and remaining parent operations/operating reserve excluded. No transfer authorized or performed.
- Source review found wCYDx constructor rejects a zero fee recipient and takes request fee/delay/duration. The designated freezer is post-deployment; do not silently install a substitute. This dependency affects vault deployment, not the core rollup launch. Preserve accepted testnet handoff evidence; no new qualification run.


## Production signer verification and upstream compatibility — v53

- [GitHub Actions run 46236202858](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46236202858) completed successfully. Job 141262678830 logs show the derived `NODE_PRODUCTION_SIGNER` address `0x67117D7fe6E8b22C5f13C658a8E3c8AFfeB8B321` matches all originally designated roles. No transaction signed or broadcast. Testnet job skipped. Retain this accepted result.
- The pinned upstream [Nitro v3.12.4 getBatchPoster](https://github.com/OffchainLabs/nitro/blob/v3.12.4/arbnode/node.go#L1343-L1346) explicitly returns `staker and batch poster are using the same address which is not allowed` if a non-Watchtower active staker and batch poster share the same address. The staker address is its DataPoster sender, not its contract wallet address. This is an upstream runtime constraint, not an agent-created launch gate. Preserve the verified GitHub signer for sequencing and batch posting; the active validator address and credential remain unset until designated. Do not substitute a different wallet, disable validation, or patch away upstream protections. Earlier common-address configuration is historical only.
- The connected blockchain hub currently lists only the two distinct historical signer addresses recorded in config v71; neither matches the designated governance/deployer. Establish the authorized owner signing route before broadcast. No key retrieval or authority change performed.
- Exact source-to-bytecode equivalence is still open: verified source retrieval for RollupUserLogic was truncated, so explorer verification and ABI checks are not proof of identical compilation. No new simulated qualification campaign launched.


## Unsigned deployment preparation — v54

- New `bridge/prepare-mainnet-v1.py` is required because configuration v71 contains symbolic dependencies but no executable transaction encoder. It consumes the existing package checksum, constructor ABIs and factory tuple; produces unsigned calldata and receipt-derived chain info without signing or broadcasting. No replacement contracts or test campaign.
- Bootstrap factory configuration resolves the previous unspecified retryable fields using SDK v0.26.0's 0.1 gwei default. The pinned DeployHelper funds four legacy keyless deployments with 0.1247 CYD plus 84,000 * 0.1 gwei = 0.1247084 CYD; ERC20Inbox submission cost is zero. Confirm actual live helper cost. The pre-signed payloads use 100 gwei: preserve startup pricing until factory and bridge bootstrap confirmed, then activate the approved 3,000 gwei floor. No public operation at a temporary lower floor is implied.
- Usage: `python bridge/prepare-mainnet-v1.py --package CurveYield_Chain_Contract_Package_v2.zip --output unsigned-mainnet.json`. Supply `--activation-rate-wei`, `--cyd`, `--pricer`, `--validator`, `--rollup-receipt`, and `--child-deposit-cyd-wei` only when respective inputs exist. The output is not a broadcastable atomic batch; verify receipt addresses on parent and estimate each transaction sequentially. The generator is source-written, not executed in this update.


## Bounded startup implementation — v55

The existing handoff workflow now has a manually dispatched mainnet-startup profile. A mainnet specialization reuses the existing handoff evidence, RPC and checkpoint helpers rather than copying testnet driver logic. It uses actual receipt-derived chain info and checks native token, parent/child IDs, allowlist, batch poster, base stake and validator inactivity setting. Standby starts without signing credentials. Active Nitro uses the verified production batch poster and a separately provisioned NODE_VALIDATOR_SIGNER; this is a proposed secret name, not a generated key or new authority. The existing eRPC candidate is rendered with Arbitrum One providers only, omitting the unconfigured private endpoint. Stage 1 dispatches stage 2 at job minute 270; promotion waits for predecessor termination and canonical checkpoint agreement, with pending parent nonces drained. Stage 2 is the final finite generation. The actual hosted-job limit applies; no permanent free hosting or indefinite loop. No mainnet runtime, tests or deployment triggered by this commit. The implementation is unqualified until actual chain startup. No public RPC origin assumed.


## Retained artifact verification — v56

The original source artifact ZIPs remain accessible and their recorded GitHub digests are pinned in v74. Generator v2 accepts the exact combined package or both verified source archives, requiring the exact production pricer artifact SHA-256. No substitute build. The existing handoff workflow's read-only mainnet-artifact-preflight profile generates reference-price unsigned creation calldata and compares actual factory/template runtime bytes against the published @arbitrum/nitro-contracts@3.2.0 package. No tests, fake parent, signing or broadcast. Raw bytecode mismatch is reported without assuming equivalence. Workflow result pending.
