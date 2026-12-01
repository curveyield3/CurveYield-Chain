# CurveYield Perps — GMX V2 implementation plan v1

**Date:** 2026-12-01  
**Status:** implementation blueprint; no source import, compilation, test, deployment, funding or market activation performed.  
**Scope:** native CYD/USD perpetuals first; additional token markets only after initial launch phases are complete.  
**Repository:** curveyield3/CurveYield-Chain, `Perps/`. Preserve all accepted chain, bridge, DEX, Safe and node work. This is a separate application campaign, not a prerequisite for the chain launch.

## 1. Target product and binding design

- CurveYield Chain mainnet: chain ID **7333** (Arbitrum One parent 42161). Existing testnet 7733 is ETH-based; do not pretend its native token is CYD. Existing RPC candidate https://rpc.curveyield.org; verify live chain identity, code and operational status before use.
- Native CYD pays chain gas. Use the existing standard wrapped-native ERC-20 **wCYD** for custody, not the parent CYD address, taxed wCYDx vault shares, a new wrapper, or a synthetic dollar token.
- Initial market tuple: `indexToken = wCYD, longToken = wCYD, shortToken = wCYD`. Choose the upstream canonical market type/salt after inspecting the pinned deploy script. One GM market share token represents the LP pool. USD is an accounting unit, not an asset deposited or owed by a stablecoin issuer.
- Traders deposit wCYD for both directions; LPs deposit/withdraw wCYD; realized PnL, funding claims and applicable fees settle in wCYD. Native wrapping/unwrapping may be exposed through the original router when ABI and refund behavior are verified. All initial market capital can be CYD; price discovery may still need external quote liquidity, and operations need native CYD for gas.
- Keep upstream linear USD position sizing, funding, borrowing, price impact, liquidation, reserves, ADL, accounting and cancellation. Do not invent an inverse perpetual engine or a second collateral ledger.
- Initial UI: trade, positions/orders, earn (deposit/redeem market shares), transaction history and Safe-controlled admin. Later markets use the same deployed factory, readers, keeper and UI; no new core per asset.
- Proposed governance: designated **child-chain CurveYield Safe** holds protocol administrative control and receives the protocol's configured fee share (not all gross fees); no authority transferred to the parent-chain Safe by assumption. Preserve existing chain-level fee distribution independently. Confirm the actual child Safe and threshold. Market creation remains role-restricted as upstream; no permissionless public listing assumed.
- Non-goals: new chain, bridge, spot DEX, freezer policy, governance token, GLV product, multichain trading, incentives, referral scheme, lending of collateral, proprietary accounting or public market creator. Preserve upstream components required by dependencies even if features are not exposed.

## 2. Source evidence and baseline selection

Candidate **GMX Synthetics v2.2**, release tag `v2.2` (GitHub release displays abbreviated commit `ee721b7`). Pin full 40-character commit and exact dependency lockfiles in phase 0; do not silently track main. Verify all applicable security fixes between the candidate and reviewed later releases before selecting final baseline. The candidate is not a certification of safety.

- [Core repository](https://github.com/gmx-io/gmx-synthetics), [v2.2 release](https://github.com/gmx-io/gmx-synthetics/releases/tag/v2.2), [v2.2 source](https://github.com/gmx-io/gmx-synthetics/tree/v2.2), [core license at tag](https://github.com/gmx-io/gmx-synthetics/blob/v2.2/LICENSE).
- The candidate license specifies a transition no later than 2026-08-31 to GPL v2 or later; its date has passed. The public [frontend license](https://github.com/gmx-io/gmx-interface/blob/release/LICENSE) has the same stated transition. Resolve exact frontend commit and all separately licensed files, SDKs, data services, dependencies, marks and notices before importing. Keep original copyright/license notices and publish corresponding source and modifications as applicable; no assumed GMX trademark, commercial API or oracle service rights.
- [MarketFactory at v2.2](https://github.com/gmx-io/gmx-synthetics/blob/v2.2/contracts/market/MarketFactory.sol): createMarket accepts indexToken, longToken, shortToken and marketType and is restricted to market keeper. Its salt includes these inputs. [GMX single-token market proposal](https://gov.gmx.io/t/single-token-pools-gmx-v2-btc-and-eth/3348) describes ETH/ETH and BTC/BTC backing and lower capacity to mitigate risk. [GMX core architecture](https://github.com/gmx-io/gmx-synthetics/blob/v2.2/README.md).
- [CurveYield AGENTS](../AGENTS.md), [launch handoff v26](../docs/launch-handoff-v26.md), [config v100](../bridge/config-v100.json), [Safe factory](../Gnosis%20Safe/Factory%20Address%20v1.md). Repository documentation records child mainnet 7333, native 3,000 gwei fee-floor design and receipt-derived deployment; handoff v26 is a snapshot, not proof that all current mainnet services are ready. The existing Safe factory record reports deployment; it does not identify the final Perps admin Safe.
- Read [GMX docs](https://docs.gmx.io/), candidate deployment scripts, oracle interfaces/providers, config and audit/changelog history. Confirm actual ABIs and linked library dependencies rather than relying on example names in this document.

## 3. Execution conventions

Execute phases in order; independent tasks within a phase may proceed concurrently. Advance from the first incomplete item, reuse verified artifacts, and fix only observed incompatibilities. Maintain one versioned deployment/configuration manifest and concise phase completion evidence (commit, artifact hashes, observed readings/receipts, unresolved issues). No redundant controller, receipt-of-receipt, unnecessary approvals or test loops. Record uncertainties as UNKNOWN rather than filling with fictitious addresses or defaults.

Future proposed layout (create files only when needed): `Perps/upstream/` pinned source or submodule with exact reproducible pin; `Perps/config/` chain/market inputs and deployed addresses; `Perps/deploy/` narrowly scoped deployment/config scripts if upstream scripts cannot be reused; `Perps/keeper/` only necessary execution service; `Perps/frontend/` licensed UI source; versioned manifest and operations runbook in `Perps/`. Prefer existing Contract-Automation compilation workflows and Blockchain Operations Hub. Do not repurpose the active Nitro handoff workflows or interfere with their signer/nonce queues.

This plan does not authorize tests, public-chain transactions, spending, setting up credentials, or creation of infrastructure. When actual implementation is requested, follow applicable Solidity skill and existing campaign authorization; planned qualification tasks require explicit permission or existing applicable authorization. Do not rerun accepted chain qualification. For authorized GitHub runs, monitor through completion, diagnose failures, repair at source and verify results under the owner's operating rules. The plan's exit criteria establish technical completion, not a new external approval service.

## Phase 0 — Freeze source, licensing, and actual chain prerequisites

0.1 Resolve the core tag to its full commit; retain package manager lockfile, Solidity version/settings, libraries, deploy script order, original audit reports, fixes, advisories and license record. Resolve frontend release to a pinned commit or use existing CurveYield UI with a separately licensed SDK as needed. Compare candidate security fixes and select the stable audited baseline with rationale. No floating dependencies.

0.2 Read current repo handoff/config and actual chain state: chain ID, genesis, RPC health, head progress (idle chain may not advance), parent connectivity, sequencer status, fee quotes, transaction limits, supported EVM hardfork/opcodes and precompiles. Determine whether native child RPC permits required calls and logs. Read existing wCYD code, decimals, deposit/withdraw ABI and actual token balances; verify standard untaxed transfer behavior and exact wrapper backing. Identify actual child Safe owners/threshold, DEX deployment and available price reference pools from verified receipts. If not available, continue all independent design/build work; defer only dependent launch actions.

0.3 Inventory current reusable Hub, compiler, scanner and Worker capabilities. Confirm Hub supports 7333 and current fee settings; reserve dedicated keeper authorization/nonce ownership, not the chain batch-poster key. Record no secrets in public repository.

0.4 Map upstream deployment graph and source files, including optional modules. Classify each required dependency as unchanged, config-only, or evidenced minimal adaptation. Review upstream oracle provider trust and frontend API dependencies. Initial market only; do not prune linked contracts prematurely.

**Exit:** pinned provenance, exact chain inputs or marked pending, explicit license inventory, dependency graph and minimal-diff scope. No production deployment until chain prerequisite evidence is available.

## Phase 1 — Import upstream and adapt network configuration

1.1 Import exact licensed source and keep upstream history/pin traceable; preserve source and notices. Use existing build tooling and original library linking; avoid translating Hardhat deployment scripts wholesale into Foundry. Where existing GitHub compilation uses Foundry, preserve upstream compiler/settings and bridge the artifact format rather than changing Solidity for tooling convenience.

1.2 Add network 7333 and a development/test configuration. Configure wCYD as wrapped native in DataStore and all relevant router/gas paths using actual receipt-derived address. Never substitute wCYDx, ETH, parent CYD or zero address. Remove reliance on fixed Arbitrum/Avalanche addresses from the new network profile only.

1.3 Inspect chain-specific gas calculation (including ArbSys/ArbGasInfo assumptions, L1/L2 data charge conversion and fee reimbursement), deployment scripts, RPC batching, timestamps, gas estimation, transaction types, EVM target and bytecode size. 3,000 gwei = 3e12 wei per gas unit in native CYD; actual fee must use RPC and includes parent-data cost where applicable. Do not apply parent ETH launch fee fields to child CYD.

1.4 Map roles and permissions from pinned code: RoleStore admin, controller, config/market keeper, order and frozen-order keeper, liquidation and ADL keeper, oracle signer/provider administration, fee handlers and any timelock. Grant only roles actually used. Controllers must remain trusted protocol contracts; never grant broad DataStore authority to the browser or generic Worker.

1.5 Create configuration for one market; retain generic token/market enumeration, no hardcoded CYD in shared accounting. Inspect every same-token path in MarketUtils and position/deposit/withdrawal code for token balance aggregation and open interest. No rewrite absent a demonstrated mismatch.

**Exit:** reproducible network config and source diff, unchanged economic engine, verified ABI mapping and no embedded secrets or irrelevant mainnet dependencies.

## Phase 2 — Oracle and reference-market architecture (critical path)

2.1 Inventory real CYD/USD price sources across child and parent venues, actual liquidity/reserves, volumes, pool implementation, time coverage, quote asset backing and price update timing. Identify whether usable direct feed exists. Alternatives: independent external CYD/USD sources; independently priced CYD/USDC or CYD/WETH plus independently verified quote/USD conversion. Do not mistake chain gas pricer, owner's configured rate, a synthetic peg, last trade, or perps mark price for a trustworthy market price.

2.2 Prefer unchanged GMX signed-oracle provider if its pinned ABI, signer set, signature domain, timestamp and minimum-signers policy fit; otherwise use the smallest compatible oracle provider implementing the exact upstream interface, with no changes to execution or PnL. Do not assume Chainlink/Pyth support CYD or 7333. Verify provider configuration through Config and readback. Configure token precision for upstream USD 30-decimal accounting with token decimal normalization; independently derive exact min/max integer price encoding from the pinned implementation. For wCYD, one price per token, not duplicate long/short observations.

2.3 Reference design: sample independent sources, robust median/outlier filtering where enough genuinely independent observations exist, liquidity-weighted or bounded time-weighted pool observations if suitable, explicit confidence interval, stale-age and deviation limits. If using cross-chain observations, validate source chain IDs, block hashes, freshness, finality/reorg policy and independent USD quote confidence. Set min/max prices with conservative spread based on measured depth/volatility. Do not manufacture independent sources from one pool or one Worker/account; signatures over the same manipulated observation do not fix price manipulation.

2.4 Ensure signed reports bind token, chain/domain, timestamp and any required block/range fields as implemented upstream; validate replay prevention, nonfuture timestamps and request-time semantics. Set freshness windows from measured chain/keeper latency; a pre-order price cannot execute a later market order contrary to upstream rules. Long-duration idle blocks are not themselves stale wall-clock evidence. Explicitly handle sequencer downtime/recovery, finality and RPC divergence; use supported uptime feed if available, otherwise an independently verified health signal and conservative fail-closed policy.

2.5 Derive a maximum safe exposure from actual spot depth and cost to manipulate a reference over the observation window; model arbitrage/attack payout against the oracle cost. A tiny CYD-only LP pool can exist without stablecoin deposits, but a reliable USD reference may require external liquidity and time. Never open trading on owner-set static prices or shallow same-transaction spot.

2.6 If feeds are stale, disagree, lose liquidity or health, stop risky executions/new exposure using existing feature flags and provider checks. Preserve safe cancellation/refunds and reductions/withdrawals only when their pricing and solvency prerequisites hold; no blind liquidation or stale-price escape hatch. Specify recovery with fresh valid observations, reconciled backlog and Safe-controlled reopening.

**Exit:** source selection and measured risk bounds, reproducible price format, provider/role plan and fail-closed policy. If no defensible reference exists, keep market disabled even if every other component is ready.

## Phase 3 — Risk, liquidity and fee configuration

3.1 Use existing GMX risk parameters; generate keys from pinned utils/Keys definitions. Configure separate long/short max OI, reserve factors, OI reserve factors, deposit/pool caps, min collateral USD/factors, size-dependent collateral factor, funding and borrowing curves, impact factors/exponents and impact pool limits, liquidation fee, PnL caps for trader/deposit/withdrawal/ADL contexts and post-ADL thresholds. Confirm exact units and which parameters are global vs market-specific. Avoid conflicting config mechanisms and direct arbitrary DataStore writes.

3.2 Derive numerical initial values only after measured oracle depth, intended LP seed and available operating funds are known. Proposed conservative pilot envelope for review, not approved launch parameters: effective leverage <=2x if enforceable via upstream collateral factors and fees; long and short OI each <=10% of stressed usable pool USD value, with an additional aggregate risk constraint implemented using existing caps; no more than manipulation-safe OI. Lower to zero when data inadequate. Do not claim these ratios alone make a market safe; tune dynamic OI and reserve factors against exact implementation. No fixed seed amount or fee split selected here.

3.3 Model correlated collateral explicitly. Illustrative arithmetic: at CYD price P0, a short with USD notional N opened at P0 earns approximately N*(1-P/P0) USD when P falls to P; its token payout before fees is that profit divided by P. At a 90% drop a 100 USD short could owe 90 USD in wCYD while wCYD liquidity has lost 90% of its USD value. Include collateral changes, long profit in a rally, skew, funding, borrowing, liquidation gaps, pending claims, impact pool, withdraw pressure, ADL, rounding and bad debt in the actual model. Stress 10/30/50/90% downward and upward shocks, prolonged one-sided OI, stale oracle, sequencer outage and fast withdrawals. Keep reserved liquidity for liabilities, never promise principal or fixed yield. Determine when reductions or ADL become necessary.

3.4 Map fee flows: position and borrowing fees, funding paid between traders, price impact, liquidation fees, execution reimbursement, LP accrual and protocol receiver. Use upstream split/claim logic and designated child Safe for protocol portion, independently of chain-native gas revenue split. Do not introduce additional tax or divert funds from LPs. Define fee values, keeper cost margin and risk-reserve treatment from measured economics and owner decisions. Execution fee deposits must be sufficient in CYD without confusing wrapped collateral with native gas.

3.5 Produce one versioned configuration with all final values, exact keys, decimals, dependencies, source/justification, and actual on-chain readback fields. Market disabled initially, caps zero wherever upstream semantics permit; verify that zero actually means disabled, not unlimited. Use existing action-specific feature controls to protect increases and deposits while enabling safe bootstrap when appropriate.

**Exit:** defensible configured envelope, seed and operating funding identified, no uncontrolled OI, all same-token accounting assumptions identified and no invented fee recipient.

## Phase 4 — Build, artifact preparation and narrowly scoped qualification

4.1 Compile through GitHub using existing Contract-Automation workflow if compatible; inspect actual triggers and logs. Keep original compiler settings, optimizer, linked libraries, metadata and constructor args. Produce ABI, creation/runtime bytecode, deployment graph, artifact hashes, source/license bundle and reproducible build instructions. Verify EIP-170/EIP-3860 limits and target-specific gas; preserve upstream linked libraries.

4.2 With applicable test authorization only, run selected upstream market and security suites including existing single-token cases. Then use existing isolated live-fork/qualification workflow and chain-appropriate RPC; no unrelated historical tests, arbitrary fuzz count or requalification of chain launch. Test fixture on ETH-native 7733 may check general compatibility but does not establish 7333 CYD fee/wrapping behavior.

4.3 Qualify actual new integration paths: native wrap/unwrap; wCYD transfer and router approval; create single-token market, bootstrap deposit, partial/full redemption, duplicate token accounting, position increases/decreases and both directions, funding/borrowing accrual, price impact, limit/stop/cancel, insufficient execution fee/refund, liquidation, ADL, cap enforcement, zero/stale/replayed/wrong-domain oracle data, timing bounds, keeper role restrictions, emergency flags, fee claims, failing transfers and rounding. Inspect actual token balances, pending requests, claims, OI, reserves, LP shares and execution fees before/after. Verify swap-only/unsupported paths remain disabled or behave as upstream; no implicit swap route needed for identical collateral.

4.4 Model execution cost with actual native floor and data charges; measure create/deploy/execute/cancel/liquidation gas. Quote native CYD budget separately from seed principal, keeper reserves, and any parent-chain operating expenses. Never reuse the chain-launch parent ETH cap as Perps spending authority.

4.5 Security review of source delta, roles, oracle/economic assumptions and full end-to-end paths, including user direct calls, market keys, malicious token/callback cases, reentrancy, griefing, keeper ordering and admin compromises. Use the existing CurveYield audit tooling when authorized; do not create another audit controller. Close actual findings or explicitly document residual risk; no real capital before unresolved critical solvency/authentication faults are fixed.

**Exit:** immutable build package and recorded scoped qualification evidence (or explicitly pending authorization); verified deploy order, measured estimates, security findings resolved within launch scope.

## Phase 5 — Deployment and ownership (market closed)

5.1 Derive exact dependency DAG from pinned deploy scripts. Expected groups, not a fabricated exact order: RoleStore/DataStore/EventEmitter; utility libraries; oracle store/oracle/providers; MarketFactory; custody vaults (deposit/withdrawal/order as applicable); handler contracts and dependencies; router/exchange router/readers; Config/fee/ADL/liquidation components. Include mandatory extra modules of selected release; do not deploy unrelated products if dependency analysis proves optional. Resolve exact constructors/link refs and record expected addresses or compute only when nonce/CREATE2 inputs known.

5.2 Use Blockchain Operations Hub authorized deployment signer (repo default deployment signer index 1 where applicable) with explicit child chain ID 7333, current nonce, bytecode hashes, gas estimate, native CYD balance, spend budget and required approval. No signing by frontend user on behalf of Hub, no export of signer keys. Use separate nonce ownership from any other active campaign; never retry an unknown tx before checking receipt, replacement hash and sender nonce. Owner-only calls through actual child Safe.

5.3 Deploy each dependency and verify successful receipt, contract address, code hash, linked libraries, constructor state and chain. Resume from manifest; do not redeploy known successful contracts. Set wrapped-native config, system parameters, provider and limited roles, then create exact wCYD/wCYD/wCYD market via existing factory. Verify Market.Props and market token code, role assignments, Config parameters, fee receiver and disabled features. Publish corresponding source and ABI; verify on scanner if supported; raw runtime comparison must account for immutable/link references.

5.4 Transfer/grant Safe admin authority, read actual role membership and remove temporary deployer admin only once Safe control is verified and no outstanding initialization needs it. Keep existing upstream timelock/security model where required; verify no hidden unrestricted signer. Restrict market listing to authorized market keeper. Pause/disable public trading and unsafe deposits until prerequisites satisfied; no seed or trade implied by deployment.

**Exit:** closed market and all necessary contracts deployed and verified, exact receipt-derived manifest, correct Safe custody, least-privilege role set, no orphaned admin rights. Deployment requires separate actual authorization.

## Phase 6 — Keeper, oracle publishing, indexing and operational recovery

6.1 Reuse Cloudflare infrastructure, proposed single `perps` Worker with frontend/API and scheduled maintenance if resource/latency needs fit. One Worker does not supply independent oracle trust or redundant availability. Separate signer privileges logically: price observation/report signing vs execution role, Safe admin never in Worker. Use existing Hub gated signing where compatible; if unattended signing unavailable, document precise capability gap and keep trading closed rather than bypassing approval. Never reuse chain poster or validator key.

6.2 Implement minimum missing keeper runtime against pinned ABI. Discover pending deposits, withdrawals and orders via Reader/DataStore/event logs; checkpoint last canonical block/hash and processed request keys durably (reuse existing store if suitable). Verify current request state and execute using fresh valid oracle data, correct acceptable prices, deadlines, gas fee and roles. Support order types actually enabled (market increase/decrease, trigger/limit/stop as supported), cancellations/refunds, liquidation and ADL. Keep retry/backoff and idempotency; detect reorgs and reconcile receipts before replay. Prioritize time-sensitive liquidation and safe exits. Never treat an RPC broadcast response as execution success.

6.3 Separate periodic discovery and trigger timing from execution demand. A one-minute Cron alone may be inadequate for perps; measure required execution latency and allowable oracle age, use existing event-driven invocation if available plus periodic reconciliation, and choose higher-frequency infrastructure only when an observed requirement cannot be met. Ensure bounded batches/concurrency, serialized signer nonce lane, RPC quota, queue age limits and balance thresholds. No repeated polling at full cost during idle conditions; price freshness still matters even without new chain blocks.

6.4 Index via existing scan service and direct RPC as canonical fallback. Store event cursor and request status (created/pending/executed/cancelled/frozen/failed), trader history, market stats and price series, deduplicate by chain/tx/log index and rewind on reorg. No external GMX backend dependency assumed. Public read API must not expose privileged execution routes, secrets, private RPC or arbitrary signing. Rate-limit abuse; use live contract reads for financial state and pending orders.

6.5 Operational runbook: lost RPC, stale/deviating oracle, sequencer restart, stuck nonce, depleted native CYD, exhausted quotas, unresolved pending orders, abnormal liabilities/ADL and compromised key. Use existing on-chain flags, cancel safely, rotate roles through Safe, reconcile all queued requests and restart from checkpoint. Monitor market solvency and available reserves, OI by side, funding, pool value, oracle age/spread, execution latency/error count, keeper gas balance and parent/child health; alert only actionable conditions. Do not automatically increase market risk limits or spend funds without authorization.

**Exit:** keeper/oracle/index operations meet measured latency and fee economics, all necessary role routes functional, recovery evidence and no blind execution. Unattended operation is conditional on actual signer and hosting capability.

## Phase 7 — CurveYield Perps frontend

7.1 Prefer licensed pinned GMX interface/SDK components for existing correct order/fee calculations, ABI encoding, validation and transaction UX. Rebrand as CurveYield, remove unsupported products from navigation without deleting required shared internals. Replace GMX remote endpoints, hardcoded chain/token lists, explorer links, indexer, oracle/keeper endpoints and wallet config only where necessary. Proposed hosts perps.curveyield.org and perps.curveyield.com require actual DNS/Worker authorization later; no host allocated here.

7.2 Chain-only wallet connector for 7333 (native CYD, actual RPC, explorer), add/switch network, clear wrong-chain handling. Display wallet native CYD vs wCYD separately, wrap/unwrap, exact allowances with user approval, transaction fee reserve and request lifecycle. Use upstream multicall/router custody path; preview actual execution fee, price impact, fees, funding, borrowing, size, leverage, liquidation price, collateral and minimum receive/acceptable price. Label estimates and timestamps; stale data must not enable an unsafe submission.

7.3 Trade interface: CYD/USD chart with historical source labels, long/short, market/limit and supported trigger orders, size and collateral controls, confirmation, position edit/close, cancel and claim funding when applicable. Distinguish transaction confirmation from keeper execution. Do not claim guaranteed fill or guaranteed liquidation price. No selectable USDC in CYD-only market unless actual later configuration changes.

7.4 LP interface: deposit wCYD (optional wrap from native), market share quote, redeem wCYD, pending queue, fees, pool capacity, PnL and actual historical returns; no promised APY. Explicitly communicate CYD exposure plus counterparty PnL and possible loss/ADL. Read price/share from upstream Reader and actual oracle inputs, not a homemade accounting formula.

7.5 Admin interface (Safe only): view market tuple, deployed contracts, role status, risk and fees, oracle status, keeper health, pause/reopen controls and market configuration proposal via exact Safe calldata. No private signer material, no bypass of on-chain auth, no direct arbitrary storage edits. Display live state and show transaction status. Keep other-token market creation interface disabled/unavailable until phase 10. Public wallet and trade UI stay readable while closed.

7.6 Verify all endpoints, decimals/precision, mobile/desktop and wallet flows using authorized qualification; cross-check data vs contract reads and actual transaction receipts. Publish required GPL source and notices; no GMX brand or external service entitlement assumed.

**Exit:** deployable UI and read API matched to actual contract ABI; no fake liquidity, prices, market status, or execution results; closed-mode and emergency messaging work.

## Phase 8 — Bootstrap and controlled activation

8.1 Confirm stable current child RPC/settlement, live wCYD wrapper, Safe control, valid oracle observations, market configuration/limits, keeper liveness/funding and independent reference depth. Confirm explicit seed amount and funding account, gas allowance and intended LP recipient. Seed funds are not deployment gas or treasury fees.

8.2 With separate actual authorization, wrap CYD as needed and deposit the owner-authorized wCYD seed through original router/request/keeper flow. Enable only necessary deposit path; trading remains closed. Verify actual minted market shares, pool balances, share price, outstanding claims, fees, and record owner/recipient and receipt. Do not mint LP shares manually or seed with taxed wCYDx. Set final risk limits scaled to verified liquidity, never assume planned deposit succeeded.

8.3 If authorized, execute smallest meaningful controlled live opens/closes on both sides and redemption within defined budget, verifying actual balance deltas, OI, fees and refunds. No artificial price manipulation or production liquidation stress tests. Use isolated qualification for adverse price cases. If permission unavailable, record pending scope and leave public risk exposure closed until necessary evidence exists.

8.4 Once oracle/risk conditions and actual qualification support activation, enable trading under pilot caps via approved Safe action; verify feature flags and live market reads. Announce only actual capability and risks. Do not allow unrestricted leverage or arbitrary listing. Track real errors and economics; stop increases if reserve/price/liveness conditions break. Funding and price impact should encourage balance without relying on assumed arbitrage or guaranteed liquidity.

**Exit:** verified CYD-only seed, controlled market functioning, documented launch config and actual activation receipt. If robust oracle, signing, authorization or liquidity absent, market stays closed.

## Phase 9 — Stabilize native CYD market

9.1 Observe actual orders, fills/cancellations, market skew, OI, pool value and liability/reserve coverage, oracle depth/uptime, liquidation/ADL behavior, trader/LP fee accrual and keeper revenue vs costs. Reconcile on-chain accounting with event index. Measure resources and optimize existing Worker routes/queries at source only when a bottleneck is observed.

9.2 Fix genuine defects with surgical changes; for parameter tuning use existing Config/Safe controls rather than redeployment. Do not retroactively rewrite prior evidence. Increase caps/leverage only with actual observed liquidity, stress results and owner-approved settings. No arbitrary waiting period or minimum volume invented; require enough representative data to support the change, otherwise leave limits unchanged.

9.3 Finalize public source, contract manifest, fee and risk docs, operations and recovery runbook, backup of artifact and configuration state. Keep market-specific config separate from chain config; no unrelated modifications to chain launch handoff. Confirm a second market can be configured from the same factory/reader/keeper without changing CYD accounting.

**Exit:** native market implementation complete and operational evidence sufficient for proposed expansion; remaining risks documented; no required dependency on a second asset.

## Phase 10 — Extend to other tokens after native launch completion

10.1 Select each candidate (e.g. actually deployed bridge WETH, WBTC, USDC or others) based on owner direction, real addresses, transfer semantics, decimals, redemption/depeg/bridge risk and reliable independent USD feeds. Bridge listing alone does not guarantee safe derivatives collateral. Do not impose a public approval bureaucracy on bridge assets; derivatives risk qualification is separate and necessary for leveraged liabilities.

10.2 Configure per-asset oracle, signed-report precision, freshness/confidence, price sources and liquidity limits. For index-only tokens verify actual supported representation/provider; do not assume virtual token addresses or unsupported feeds work. Keep market tuples generic: single-token A/A/A backing, mixed A/stablecoin backing, or supported synthetic index backed by other eligible assets. No stablecoin funding requirement for CYD initial pool; later mixed markets can require stablecoins if chosen.

10.3 Use existing MarketFactory with authorized role and new market tuple/salt, separate market token, market-specific pool caps, OI/reserves/PnL limits and actual seed. Never transfer CYD pool balances into another market by default; preserve isolated custody and accounting. Verify global settings changes do not inadvertently alter the native market. Reject fee-on-transfer/rebasing/yield-share collateral unless actual upstream compatibility and accounting are established; use unchanged supported token first.

10.4 Dynamically enumerate enabled markets from actual on-chain config/Reader; add labels, decimals, charts and pair selector; adapt keeper/indexer discovery to new markets without new per-market service. Reuse same deployment and operational workflow. For each new asset qualify only new oracle/decimals/collateral/risk interactions and essential regression scope if authorized; don't repeat full launch campaign. Bootstrap closed, verify seed and activate only under actual authorization and defensible limits.

10.5 Optional later products (GLV aggregation, permissionless listing, multi-collateral extensions, rewards) remain independent proposals requiring owner scope. No initial architecture rewrite to accommodate speculative features.

**Exit:** additional markets can be created and operated via existing core without affecting CYD; each actual market has its own recorded inputs, verified configuration and risk envelope.

## 4. Critical dependencies and unresolved owner inputs

| Item | Current plan disposition |
|---|---|
| Full upstream pin and security patch review | Phase 0; candidate v2.2 only |
| Actual child RPC, wCYD, Safe and DEX addresses | Obtain from current receipts/state; do not guess |
| Defensible CYD/USD price | Critical unresolved dependency; phase 2; no public trading absent it |
| Seed liquidity, treasury/fee share, caps, leverage | Owner values and measured risk; illustrative pilot only |
| Keeper funding, unattended signing, execution latency | Confirm Hub and Worker capabilities; no authorization bypass |
| Domain names, frontend exact source | Proposed, not authorized deployment |
| Test/compile/deploy authority | Future implementation campaign; no operations in this documentation task |
| Compliance/license obligations | Verify pinned licenses, dependencies, applicable trading/service requirements before public access; no assumed legal clearance |

## 5. Completion checklist and first action

- [ ] Pinned license-compliant source and reproducible build.
- [ ] Verified native wrapper and exact chain configuration, no unrelated edits.
- [ ] Oracle reliable enough for proposed exposure; stale/outage controls verified.
- [ ] Single-token accounting, risk/fees and authorized qualification complete.
- [ ] Receipt-verified core and wCYD market; child Safe administration and fee receiver.
- [ ] Keeper execution, liquidations, ADL, indexing and recovery operational.
- [ ] Native wallet/trader/LP/admin frontend verified.
- [ ] Seed deposited solely in wCYD, activation verified under agreed risk limits.
- [ ] Native market operationally stable and documented.
- [ ] Additional market onboarding works through existing components after initial phases.

**Next action upon implementation authorization:** begin phase 0; pin the audited upstream source, obtain receipt-derived child chain inputs, and establish whether a defensible CYD/USD reference exists. Oracle analysis and source review can proceed in parallel. Do not wait for every independent launch dependency to build the unaffected components. Do not broadcast, seed or activate until actual requirements and authorizations are met.
