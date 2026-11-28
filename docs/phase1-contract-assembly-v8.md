# Phase 1 contract assembly v8

Compiled candidate for design v24; source and compilation complete for the selected components below. Phase 1 is not closed; neither a qualified nor a deployed release.

- CYD: minimal OpenZeppelin ERC20Capped + Ownable composition, v5.0.2 (dbb6104ce834628e473d2173bbc9d47f81a9eec3). One billion fixed cap; owner-only mint, no public burn, zero initial issuance; final owner supplied at deployment. Native OpenZeppelin accounting and authorization are reused. No unchanged concrete configured contract from that library meets the required mintable/capped combination; this is a minimal composition, not a rewritten token. Exact derived implementation has no separate production or audit record.
- wCYD: WETH9 source from gnosis/canonical-weth commit 0dd1ea3e295eef916d0c6223ec63141137d22d67 with metadata only changed and modification notice; GPL-3.0-or-later preserved in full. Canonical Ethereum WETH9 production reference 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; exact deployed bytecode parity not claimed. Legacy withdraw stipend semantics retained.
- wCYDx: existing CurveYieldXToken.sol recovered from user Library, original 14,731-byte source, unchanged. Existing ERC4626, route and paid delayed exemption methods retained. Underlying constructor expects wCYD ERC20 metadata. Deployment owner/fees/delay and duration remain configurable; no values invented. Check Nitro BLOCKNUMBER semantics before qualification of block-based exemptions.
- Pricer: unmodified Nitro contracts v3.2.0 pinned at 2695e7b3e3f460531e2b77fed48a60561c54d90e. Compile with original dependency context (OZ 4.7.3) and actual ISequencerInbox.IFeeTokenPricer. Constructor owner is deployer; transfer to intended owner later. No initial exchange rate assumed.
- Quicknet, Symbiotic and bridge: preserve existing source pins and original deployment contracts. Compile in isolated upstream contexts. Quicknet uses a Prague-compatible compiler target rather than Osaka default, because selected Nitro requires EIP-2537 compatibility without assuming Osaka opcodes. Symbiotic original Cancun build. Bridge uses original Hardhat build with lockfile and its declared Nitro 1.1.1 dependency; actual Nitro 3.2.0 counterpart compatibility still requires direct integration qualification.

## Compilation route

The existing Nitro benchmark workflow has no Solidity compilation job. Add a narrowly scoped phase1-contracts profile to the same workflow, without creating a new workflow or triggering unrelated testnet jobs on Phase 1 commits. Use exact checkout revision and source pins, separate compiler/dependency contexts and upload build logs, ABIs and bytecode artifacts. No tests are executed by this compile profile. Full scoped functional qualification is still required before delivery as qualified.

## Remaining Phase 1 dependency

Exact 70/10/20 reward attribution depends on canonical producing-sequencer identity and native execution-fee accounting. A generic fixed-recipient splitter would not satisfy the accepted design. No placeholder reward contract, arbitrary privileged reporter or duplicate accounting added. Resolve the interface with Phase 2 canonical enforcement; do not claim this component implemented. Symbiotic configuration and bridge deployment wiring remain to be qualified, with final addresses/roles and initial issuance/rate still unset. Compilation is not proof of ABI compatibility or security. The existing ETH testnet remains unchanged.

Build status: all five compile jobs passed. See evidence and outstanding dependencies below.

## Verified compilation record

Source commit: `73fc1d603dd0d586a886597bba7e0c2c6fd2d097`. Existing [workflow run 46107515011](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46107515011) concluded success at 2026-11-28 04:28:51 UTC. All five targeted jobs passed; unrelated testnet jobs skipped. The exact five downloaded artifact ZIPs matched GitHub's SHA-256 digests and passed ZIP integrity checks. Compiler inputs reproduce the committed CYD, wCYDx and WETH9 Git blob hashes. No functional tests or deployment transactions were executed.

| Build | Compiler and target | Artifact ID |
|---|---|---:|
| CYD / wCYDx | 0.8.25 Cancun, optimizer 200 | 15247768433 |
| wCYD | 0.5.17 Istanbul, optimizer 200 | 15247768433 |
| Fee pricer | 0.8.17 London, optimizer 2000 | 15247999050 |
| QuicknetRegistry | 0.8.30 Prague, upstream optimizer disabled | 15247814927 |
| Symbiotic | 0.8.25 Cancun, optimizer 200, via IR; 163 files | 15247014960 |
| Yield bridge | 0.8.16, upstream Hardhat settings; 147 files | 15247069524 |

| Contract | Runtime bytes | Creation bytes |
|---|---:|---:|
| CurveYield (CYD) | 2352 | 3105 |
| WETH9 (wCYD) | 1763 | 2060 |
| CurveYieldXToken (wCYDx) | 10643 | 12139 |
| OwnerAdjustableExchangeRatePricer | 863 | 1101 |
| QuicknetRegistry | 6903 | 6931 |
| Vault | 18978 | 19339 |
| VaultConfigurator | 1709 | 1923 |
| OperatorNetworkSpecificDelegator | 9675 | 10177 |
| Slasher | 7498 | 7887 |
| L1AtomicTokenBridgeCreator | 18832 | 26552 |
| L1OrbitYbbERC20Gateway | 14122 | 14154 |
| L1OrbitYbbCustomGateway | 13331 | 13363 |
| MasterVault | 17207 | 17239 |
| MasterVaultFactory | 17934 | 17966 |
| DefaultSubVault | 5838 | 6940 |
| L2ERC20Gateway | 5229 | 5261 |
| L2GatewayRouter | 4156 | 4188 |

Selected contract artifacts are below the 24,576-byte deployed code limit. Actual deployment costs are not measured. Compiler warnings and detailed build metadata remain in the original artifacts.

## Direct ABI compatibility checks

- Compiled CYD and wCYD match all IERC20Metadata function signatures, return types and mutability. The compiled XToken constructor consumes an ERC20 metadata address, name, symbol, owner, recipient, request fee, delay and duration; its underlying balance and exact-transfer calls match the wCYD functions. Runtime deposit/withdraw behavior and block-based timing remain unqualified.
- Compiled pricer `getExchangeRate() -> uint256` matches the pinned IFeeTokenPricer function signature; the implementation is view while the interface permits nonpayable implementations. The initial exchange rate must use CYD per ETH scaled by 1e18, as in v24.
- Yield-bridge compiled parent-facing ABIs were checked against Nitro contracts commit `2695e7b3e3f460531e2b77fed48a60561c54d90e`: `bridge()`, `nativeToken()`, `rollup()`, `activeOutbox()`, `l2ToL1Sender()`, `calculateRetryableSubmissionFee(uint256,uint256)`, `getProxyAdmin()`, `chainId()`, and the nine-argument `createRetryableTicket(address,uint256,uint256,address,address,uint256,uint256,uint256,bytes)` match their checked source-level counterparts. Nitro's custom-token inbox returns zero for the submission-fee calculation. These comparisons are not a guarantee of full bridge behavior or actual deployed ABI availability.
- Compiled QuicknetRegistry exposes `proveRound(bytes,uint64)` and `roundRandomness(uint64) -> bytes32`. Cryptographic correctness and deployed precompile availability remain unqualified. No replacement randomness mechanism introduced.

## Symbiotic configuration binding (source-verified, not deployed)

Reuse the pinned factory and vault configuration primitives. The upstream DeployCoreBase registration order gives Vault version 1, OperatorNetworkSpecificDelegator index 3 and Slasher index 0. Those numbers apply only if the target factory actually follows that registration order; read the target implementation pointers before use. Existing compatible deployments should be preferred over redundant factories once verified.

- Native `VaultConfigurator.create` takes a tuple of version, owner, vaultParams, delegatorIndex, delegatorParams, withSlasher, slasherIndex, slasherParams. Use the original ABI encoding rather than a custom wrapper contract.
- Vault InitParams: parent CYD collateral; treasury as burner/recipient; epochDuration 1209600 seconds; no depositor whitelist and no deposit cap; depositLimit zero when disabled. Actual owner, role holders, network, operator and treasury addresses remain deployment inputs. Do not assume a particular owner address or a new admin restriction.
- Delegator InitParams binds one registered network and operator, plus native base parameters (defaultAdminRoleHolder, hook, hookSetRoleHolder). Use the selected native operator/network-specific delegator and native opt-in services. The network's native maximum limit must not impose an artificial cap (uint256 maximum is the candidate unlimited limit; actual configured state must be checked). The native stakeAt function requires both operator-to-vault and operator-to-network opt-ins and uses the lesser of active stake and network limit. Aggregate only eligible, nonduplicated stake under the accepted election policy, excluding pending withdrawals. The 50,000 CYD minimum is the canonical election admission threshold, not a native deposit minimum.
- Direct Slasher InitParams contains isBurnerHook. False is the proposed minimal setting for direct treasury receipt, with no new burner callback. Vault.onSlash sends actual slashed collateral to its configured burner. Slasher restricts caller to the registered network middleware and enforces the native epoch-based capture window. The middleware still must verify objective evidence and compute the authorized 10% amount. No discretionary slashing authority or proof bypass has been introduced.
- Native withdraw/redeem remove active stake immediately and allocate claims to the following epoch; native claim eligibility and slashing window must be verified in the integration. The approved 14–28-day withdrawal policy is not a new cooldown contract.

Source references: pinned Symbiotic [DeployCoreBase](https://github.com/symbioticfi/core/blob/7cb06639c5cd656d1d212dafa2c270b5fde39306/script/deploy/base/DeployCoreBase.s.sol), [DeployVaultBase](https://github.com/symbioticfi/core/blob/7cb06639c5cd656d1d212dafa2c270b5fde39306/script/base/DeployVaultBase.sol), [Vault](https://github.com/symbioticfi/core/blob/7cb06639c5cd656d1d212dafa2c270b5fde39306/src/contracts/vault/Vault.sol), [BaseDelegator](https://github.com/symbioticfi/core/blob/7cb06639c5cd656d1d212dafa2c270b5fde39306/src/contracts/delegator/BaseDelegator.sol) and [Slasher](https://github.com/symbioticfi/core/blob/7cb06639c5cd656d1d212dafa2c270b5fde39306/src/contracts/slasher/Slasher.sol).

## Outstanding implementation boundary

The pinned Nitro [tx_processor.go](https://github.com/OffchainLabs/nitro/blob/960ca0aa66b3c769a17f20e3bca6fab68f663f54/arbos/tx_processor.go) EndTxHook (lines 854–907) credits native fee accounts directly via MintBalance: infra receives a minimum-base-fee portion, network receives the balance, and poster fees go separately to L1PricerFundsPoolAddress. Multi-dimensional refunds debit the network fee account. StartTxHook also accounts for retryable funding/refunds; tip recipient is the network fee account. An ordinary receive-based Solidity splitter does not intercept these native state credits, and a fixed recipient cannot represent the actual eligible producing operator per canonical block. Preserve the existing parent cost-recovery accounting and bind net execution fee allocation to the canonical producer identity in the runtime/enforcement integration. This is a real implementation dependency, not a new approval gate. No standalone splitter was written.

Remaining: exact 70/10/20 attribution implementation, live-fork qualification and full integration, deployment-time owner/recipient/initial issuance and fee inputs, actual bridge routing and collateral middleware configuration. No phase completion claimed, no deployed state changed. The approved seven-phase roadmap remains unchanged.

## Artifact integrity

| Artifact ID | SHA-256 |
|---:|---|
| 15247768433 | d3c5f8d441864b614420145afa151e82d36800a9dc1098ed800778ac0ebc718d |
| 15247999050 | 200704ddf915819296930962df41ec4ed2e803b2ed3aeb5c01f6a36587f27754 |
| 15247814927 | 0dc4534bd1f6552a5946e537631be5b5237adaaa4723551c5702089841167612 |
| 15247014960 | dda80b0d9329a1254d93f2022098413ab4a237c73683e3e6ef903393cd2c58ea |
| 15247069524 | a3504653120ad96a1fe6f003c4188e0c7729c8b06c75d0f501f5e1a806b070a4 |

Combined candidate archive `CurveYield_Phase1_Compiled_Candidate_v1.zip`, 15,736,344 bytes, SHA-256 `38e7a1063b992a4c240d09ef3c1fa545b791829e0a0c1d2bf65099b0ef2a9c10`, contains original five CI artifacts and manifest with 24 selected contract artifact records.

## Parent-chain precompile availability (read-only follow-up)

At 2026-11-28 04:33:41 UTC, the existing Blockchain Operations Hub Arbitrum One RPC returned HTTP 429. A paced retry on the same configured RPC succeeded at 04:34:43–04:34:46 UTC, chain ID 42161. No new provider or paid endpoint was installed.

The exact compiled Quicknet BLS2 library uses EIP-2537 G1 addition (0x0b), pairing check (0x0f) and field-to-G1 mapping (0x10), plus modular exponentiation (0x05). Read-only latest-block eth_call probes returned:

| Precompile | Input | Observed result |
|---|---|---|
| 0x0b | 256 zero bytes (two infinity points) | 128 zero bytes (infinity) |
| 0x0f | 384 zero bytes (one infinity pair) | 32-byte integer 1 |
| 0x10 | 64 zero bytes (field element zero) | 128 bytes representing a nonzero G1 point |

These responses establish availability of the three EIP-2537 precompiles at the observed RPC state, not full cryptographic verification of Quicknet beacons or a pinned-block fork test. Official [ArbOS 51 release documentation](https://docs.arbitrum.io/run-a-node/arbos-releases/arbos51) confirms that EIP-2537 is enabled in ArbOS 51 after being disabled in ArbOS 40. The pinned registry remains experimental and must be qualified with actual Quicknet beacon signatures. No new test source or transaction was created.

The pinned Symbiotic Core integration constants list Ethereum, Holesky, Sepolia and Hoodi, not Arbitrum One; the official current address documentation also does not identify an Arbitrum One Core deployment. This is not proof that no compatible deployment exists. Do not assume Ethereum deployment addresses exist on Arbitrum. Resolve target deployment reuse by actual code/ABI checks before deploying any new factories.

Build warnings are preserved, including XToken lint notices, unused Quicknet optional dependency warnings, and Symbiotic/bridge upstream compiler warnings. Compilation success is not a security audit or functional qualification. Phase 1 status remains unchanged.

## v35 wCYDx implementation and provisional parent-fork qualification — v4 update

The historical v24 build records above are retained as evidence of the older revisions. The controlling economics are [design v35](yield-bridge-v35.md); the old 70/10/20 allocation and unchanged XToken descriptions are superseded.

Updated XToken source commit ebfe50467762e87b32dc9fb72461a65c5e08d0f5, source blob ba23fa79c832c6864f3464e94bb7d43e6761fb35. Existing SushiBar accounting, one feeRecipient, actual burns, transfer exemptions and native request-fee path retained. Rate scale 100000, caps 125/125/3500, one total withdrawal rate, equal fee-share allocation with integer remainder burned, current-holder exemption evaluated at execution. Standard ERC4626 previews quote the configured nonexempt rate because they lack a holder parameter; previewRedeemFor/previewWithdrawFor expose exact holder-specific fee quotes and maxWithdraw uses the holder. Fee configuration ABI intentionally changes from four Bps inputs to three rate inputs. No production integration has yet been migrated to the new ABI.

Initial run [46119289929](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46119289929) compiled all three token contracts successfully but failed fixture setup: vm.getCode could not read out-legacy/WETH9.sol/WETH9.json. Corrected narrowly scoped Foundry read permission and reran at identical Arbitrum One fork block 528220085. Retry [46119355442](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46119355442), commit 598d665a91c352e5b774a686ac32827ba7e5e6b0, job 140900203056, terminal success, 6 passed/0 failed/0 skipped. Test blob 3f589e0ee9424ffbf34e5294b09a1c83c6625aec. Tests cover cap and authority, current-holder whitelist and delegated exits, deposits/mint/metadata/backing, request/path exemptions, transfer taxes/burn/delegation, withdrawal split and exact-assets accounting. All actions isolated to fork; fee sink is a test fixture, not deployed MegaFreezer. No production transaction or existing ETH testnet change.

Compiler evidence: CurveYield 2352/3105 runtime/creation bytes, WETH9 1763/2060, XToken 10986/12482 (343 bytes larger than previous XToken runtime, 13590 bytes headroom). Existing compiler/lint notices retained. Artifact 15252893335, 392983 bytes, SHA256 5b60b7a5b54d0ea6a9be4baf612e45beaaceada92b4fffc8a5e305e5f08e4ae8. This is provisional parent-fork coverage, not full child-chain qualification: chain 7333 is not deployed, actual freezer, bridge, native fee/refund accounting, staking exits and production configuration are not exercised. Requalify the complete affected suite on the mainnet-equivalent CYD chain when available, including Nitro block-number semantics. Do not mark Phase 1 closed. Next unfinished source component: permanent freezer/MegaFreezer; then collateral exit fee and canonical execution-fee integration. No additional approval gate introduced.


## Freezer and collateral exit fee qualification — v5 update

GitHub terminal job logs and artifact metadata were independently rechecked. The three previously successful runs remain accepted; the previously pending BoLD qualification is now successful.

| Target | Run | Test results | Artifact ID |
|---|---:|---|---:|
| wCYDx | [46119355442](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46119355442) | 6 passed, 0 failed | 15252893335 |
| Local freezer/MegaFreezer | [46119671480](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46119671480) | 4 passed, 0 failed | 15253425396 |
| Symbiotic collateral | [46119854067](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46119854067) | 3 passed, 0 failed | 15253561577 |
| BoLD collateral | [46136307025](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46136307025) | 3 passed, 0 failed | 15259442966 |

Freezer qualification covers snapshot replacement, local custody and share growth, caller-funded messaging via the Arbitrum One endpoint, and oracle/missing coverage. Actual cross-chain delivery, canonical backing mappings and LayerZero support on chain 7333 remain unverified. Symbiotic qualification covers individual/delegated claims, batch/redemption, post-slash payout, and the 0.5% actual payout fee. No mainnet deployment.

BoLD recovery: original run 46120684172 failed during fixture setup on unsupported ArbSys precompile execution. Commit 3b10c527708b595b86b1e5c82c3d3cc34bfccba1 models only ArbOS detection and block number in the local test fixture, and adds the existing fixture patch to the existing workflow path filter. Run 46135908570 hit unavailable historical RPC state. Run 46136039240 exposed a block-number parsing error; commit d3f64e026fb5bfc9ee8c8f8d70dd27a33f0c22a2 uses cast block-number and preserves the exact pinned block metadata. Run 46136123796 passed bridge template initialization but hit NotActivated on modern CYD artifact deployment under the inherited London test execution hardfork. Commit 12d52be034714f56a9204c22ab4473fcb8eaa2d3 selects Cancun test execution independently of the upstream compiler targets. Production contract sources, compiler settings, payout assertions and fee logic were unchanged by recovery. The raised local test harness code-size limit does not apply to production artifacts.

Successful run 46136307025, job 140952274621, terminal success at 2026-11-28 10:42:18 UTC; Foundry 1.10.1, parent chain 42161 block 528260550. testCYDConfirmedChallengeRefund, testCYDForcedRefund and testCYDValidatorPayout all passed, zero failed/skipped. Runtime/creation bytecode: CYDRollupUserLogic 17631/18264 bytes; CYDEdgeChallengeManager 23946/24487 bytes. Both production runtimes fit EIP-170; challenge manager has 630 bytes headroom. Actual CYD and MegaFreezer candidate artifacts deployed only inside the fork. Artifact 15259442966, 3522370 bytes, GitHub-reported SHA256 007790976ad26650e136b9cb9bc9abfb78586dcc9f76465b48a05cce37f6ba23. Other rechecked artifact digests: freezer 0f5ef3993cefb8a8913975fa4cd68534fa0b4c81275027a0936d5192f1ac3fd1; Symbiotic c904164f04dc568e239c5ef9a949a567292e03a277a09a69be9d7d3c3a6ff4cb. No claim of independently downloaded ZIP verification for these newer artifacts. The successful workflow was monitored through terminal completion; the additional ten-minute observation minimum for this run was not established.

**Current boundary:** 16 targeted tests pass, but all are provisional development coverage. Actual ArbOS behavior is not qualified by the two modeled precompile calls. The remaining native execution fee allocation is exactly 35/35/10/20 (treasury/home freezer/operations/actual canonical producing sequencer); the old 70/10/20 record above is historical. Pinned Nitro block_processor.go createNewHeader currently derives Coinbase from the incoming L1 message poster, not a verified elected operator. Native fee/refund accounting must therefore bind to canonically enforced producing identity; do not substitute the poster, a fixed reward address, or a discretionary reporter. This is a Phase 1/2 implementation dependency, not a new approval gate. Randomness verifier, bridge and full child-chain integration qualification remain outstanding; no Phase 1 closure, existing testnet modification or production transactions.


## Quicknet upstream vector qualification — v6 update

Existing QuicknetRegistry source remained unchanged at randa-mu/bls-solidity commit 11af179a8287d978659aae07adb66aa60f64b8a6. Workflow commit 9a0ff3865d623fc44c6bb559b009b10900c65bd2 adds a Quicknet-only selector to the existing compilation job and invokes the pinned upstream registry table test using its locked Soldeer dependencies. Production build remains Solidity 0.8.30 Prague, runtime 6903 bytes, creation 6931 bytes.

[Run 46136585631](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46136585631), job 140953142461, terminal success at 2026-11-28 10:44:43 UTC. Fresh exact parent fork block 528261113, chain 42161; test runtime Prague. Upstream table_prove_sample passed (7 rows, 1 reported test, 0 failed, 0 skipped). Source data contains two qualifying BLS12381 Drand rows, rounds 20791007 and 20905307; five nonmatching rows are returned from without asserting signature verification. Relevant rows assert successful proveRound and sha256(signature) equality. Do not represent this as seven beacon verifications. Artifact 15259917079, 422725 bytes, GitHub-reported SHA256 384ba6a3c6d11695755d76df270dc91c1bb6151f9204103565ba7d64802ac7fa. Run observed through completion, not a separately established ten-minute observation interval.

Aggregate: 16 previous targeted tests plus one upstream Quicknet table test (17 reported tests, zero failed in successful runs). Prague fork execution uses simulated standard precompile behavior; prior read-only actual ArbOS precompile availability remains separate evidence. This does not establish registry canonical serialization security, live round availability, canonical schedule activation or parent-to-child agreement. No production deployment. Native fee attribution remains unimplemented; actual canonical producing-operator identity is still required, with ordinary parent batch posters and delayed-inbox messages kept distinct. Gas pricer functional and bridge qualification, revenue conversion and complete child-chain integration remain outstanding. Phase 1 remains open.


## Native settlement, pricer and election qualification — v7 update

The permanent-freezer candidate now includes NativeFeeFreezerSettlement: permissionless settlement of its entire native balance to the immutable parent freezer through ArbSys.withdrawEth(address). Parent receipt still requires actual outbox settlement. Run [46137085873](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46137085873) passed 5 tests, including the additional settlement fixture. Settlement runtime/creation 424/593 bytes; MegaFreezer 6744/8041 bytes. Artifact 15260421376, 597918 bytes, GitHub SHA256 4fec1e42ade76d5e886a3ea0bdd4b51f7809e852218a0b0cae449be9f443ecc6. Actual native bridge settlement is not yet qualified.

The unchanged upstream OwnerAdjustableExchangeRatePricer and ERC20 Inbox were exercised against three rates (1, 100 and approximately 0.333333333333333333 CYD/ETH), including owner configuration, spending report and delayed-accumulator behavior. Run 46138150099 failed when fixture RAND.Bytes32() consumed vm.prank before enqueue; correction commit 5df803a81691963d5bdba8840f71d80e8b2c890c preserves the native authorized caller. Retry [46138297631](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46138297631), job 140958417609, passed 3/3; parent fork block 528265382. Pricer runtime/creation 863/1101 bytes. Artifact 15260463685, 2194692 bytes, GitHub SHA256 039bbcd48da95c3eb9483eeea0b8a82c11db7de3f38e2ed8f920806706fec3b9. Actual child reimbursement and production exchange rate remain unqualified.

Aggregate Solidity development evidence: 21 reported tests in the latest successful component runs (6 wCYDx, 5 freezer, 3 Symbiotic, 3 BoLD, 1 Quicknet table test, 3 pricer). This does not represent 21 tests of a single deployed integrated system.

Election patch v6 at 79fc7951076dcb48b447bde368fd2f3c649c2ef4: [run 46138975815](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46138975815), six Go test groups passed. Artifact 15260603454, 1210 bytes, GitHub SHA256 1e2b6f99b8d3dc856a617056362562d00337bedfaacd260f0456c91f08d2fcf5. Election arithmetic, net revenue splitting, canonical commitments, signed envelopes, RPC parent candidate reader and delayed publication storage are tested. Parent candidate RPC data is not itself a consensus proof.

Patch v7 at 055d6bc48ef5911ca44a57b51c141b02967307bd adds genesis-bound election configuration and canonical block-processing intake for native replay and WAVM. Seven Go test groups passed in run 46139283272; full build failed on an upstream Yul lint parser error after successful compilation. Commit 0e7eabfdc0117370c201c913d469b6e83cd9f990 scopes the workaround to that Yul build; run 46139541178 advanced past Yul and failed on missing local precompile dependencies. Patch v8 at e62bbac6563ddee26783e5ed46fdcfcd2da48bbf adds native wallet signer integration; run 46139671329 passed seven Go test groups but encountered the same missing dependencies. Commit 41033f8f9c369877c39127ec3443b374b7fae074 initializes both pinned local precompile submodules; [run 46139858425](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46139858425) was still running at the time of this record. No full Nitro or WAVM qualification claimed. A complete native and replay build, actual canonical publisher with objective parent snapshot and beacon verification, reorg/handover behavior, native net fee attribution and integrated child-chain qualification remain necessary. The ten-minute per-run monitoring requirement has not been established for these runs. No existing testnet change or production deployment.

## Native and replay build evidence — v8 update

Verified terminal results as of 2026-11-28, superseding the pending build statements above. Pinned Nitro revision 960ca0aa66b3c769a17f20e3bca6fab68f663f54. These are build and isolated development qualifications, not an integrated child deployment.

| Patch / scope | Workflow | Result | Artifact |
|---|---|---|---|
| v8 replay | [46140214338](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46140214338) | 7 Go groups and replay build passed | 15261097792 |
| v8 native | [46141001639](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46141001639) | Native executable build and version invocation passed | 15262880875 |
| v10 fee accounting | [46141454154](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46141454154) | 8 Go groups and replay passed | |
| v11 settlement configuration | [46141865704](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46141865704) | 9 Go groups and replay passed | 15262221548 |
| v12 parent candidate | [46142117277](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46142117277) | 9 Go groups and replay passed | 15262865802 |
| v13 snapshot proofs | [46142390278](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46142390278) | 10 Go groups and replay passed | 15262766813 |
| v14 handover | [46142743754](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46142743754) | 10 Go groups and replay passed | |
| v15 reorg | [46143094889](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46143094889) | Election job passed 10 groups and replay; native job still running at this record | 15262523324 |
| v16 actual native balance settlement | [46143411807](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46143411807) | Running at this record | |

The v8 native build recovered missing pinned Wasmer and SoftFloat dependencies; the replay build recovered missing WABT tools. The native artifact's GitHub-reported ZIP SHA256 is 609dfdad8199803637c353b9581b9245c5c3a3d3cbbd45b2a6859d8aa29cca37. The v15 replay artifact's reported digest is 0eb11f2400cb5641ef35865ab06bf996fe260c138e626d7b61d3ab3115c3384f. The ten-minute per-run monitoring requirement has not been established for every run.

Native fee collection and deterministic distribution are implemented, but actual state transitions, refund correctness and canonical producer attribution require native execution qualification. The v16 targeted test checks native StateDB credits, refunds, settlement, conservation, rollback and no-producer handling. Retention of the unearned producer share in the collector is a provisional implementation choice, not a confirmed economic instruction. Cross-block retryable refund obligations and native fee collection must be verified before activation. Reorg recovery resubmits signed user transactions using normal Nitro submission; queue timeout and forwarding policy remain relevant. No native handover runtime test has yet passed.

Parent snapshot proofs reuse pinned Geth trie verification. These proofs require independently authenticated parent hashes; neither RPC finalized tags nor an aliased publisher address alone prove the full stake set or finality in consensus. Offchain Labs Block Hash Pusher (a45934f9c6dba76d4cf5ed7b976bb1dc5e2a2fe7) can relay recent parent hashes through the native inbox but is not a complete finality or eligibility verifier. Nitro's existing L1BlockHash storage is not a substitute: its skipped-block values are synthetic. The existing delayed sequencer supports full-finality fetching and accumulator checking; this is useful for local sequencing, not a new consensus proof or permission to weaken the specified finalized-parent boundary. The four-epoch lead and suspension on unavailable schedules remain unchanged. Objective slashing, complete historical Symbiotic state/eligibility proofs, canonical publication, and full native/child integration remain open. No production or existing testnet changes.
