# CurveYield mainnet contract registry v1

Snapshot: 2026-12-02 UTC. Parent chain: **Arbitrum One (42161)**; child chain: **CurveYield (7333)**. This is a human-readable address directory, not a replacement for the receipt journal, source-verification records, or the deployment runner. Addresses are chain-specific; identical addresses on different chains identify separate contracts. Native CYD on 7333 is a native currency, not a separate ERC20 contract; use wCYD for its ERC20 wrapper.

## Coverage

- 28 CurveYield-specific Arbitrum deployments, including 3 factory-created MasterVault infrastructure contracts discovered during this inventory; 18 related pre-existing parent dependencies listed separately.
- 72 known CurveYield contracts, including implementation contracts, proxies, deterministic helpers, internal code-data stores and four latest CYDx suite contracts.
- Parent inventory uses confirmed deployment receipts, [config v100](../bridge/config-v100.json), Arbiscan source publication and live factory getter readbacks. Child base inventory is extracted from the existing [scanner provenance catalog](../scan/worker-v11.mjs) and reconciled against successful child creation receipts for blocks 100–132; the child RPC head was 132 (0x84). Earlier child records retain their scanner provenance, rather than claiming a fresh all-block replay.
- Coverage is the known production deployment inventory, not an exhaustive trace index of arbitrary future user-created pools, vaults, tokens, or hidden internal CREATE operations. Native precompiles, undeployed candidates, testnets and EOAs are excluded. The scanner contract-list endpoint returned a Worker exception during this review; the child baseline and direct RPC receipts were used instead. Do not infer source-verification status merely from an entry's inclusion.

## Arbitrum One — CurveYield-specific contracts (28)

| Contract | Address | Purpose |
|---|---|---|
| CYD (CurveYield) | [`0xcd01ee483a91177dfd70e4feea4f9dfe150f3078`](https://arbiscan.io/address/0xcd01ee483a91177dfd70e4feea4f9dfe150f3078) | Canonical capped CYD ERC20 and native fee/staking token backing the L3. |
| OwnerAdjustableExchangeRatePricer | [`0x34ac1f4e8ae118871e72445360d70e06e98445af`](https://arbiscan.io/address/0x34ac1f4e8ae118871e72445360d70e06e98445af) | Converts native CYD fees to parent ETH pricing using an owner-adjustable rate. |
| RollupProxy | [`0xac3ec15201a21feed4600424ffa36531ac29a9b0`](https://arbiscan.io/address/0xac3ec15201a21feed4600424ffa36531ac29a9b0) | CurveYield rollup state, assertions, validator and rollup administration proxy. |
| ERC20Bridge proxy | [`0xc1066f2cd8d340456450224c5d46921b3fbe3cad`](https://arbiscan.io/address/0xc1066f2cd8d340456450224c5d46921b3fbe3cad) | Native CYD custody and parent/child message accumulation. |
| SequencerInbox proxy | [`0xd5ad6ca18c956772bf98d20b46d662d0b410d765`](https://arbiscan.io/address/0xd5ad6ca18c956772bf98d20b46d662d0b410d765) | Accepts authorized sequencer batches and enforces delayed message rules. |
| ERC20Inbox proxy | [`0xde4d823525352007e64b9388d4b88bc1cfbba8bc`](https://arbiscan.io/address/0xde4d823525352007e64b9388d4b88bc1cfbba8bc) | Native CYD deposits and parent-to-child retryable messages. |
| ERC20Outbox proxy | [`0xf9fce1b2857e08d4cfaffd7274449b92e4ea5eea`](https://arbiscan.io/address/0xf9fce1b2857e08d4cfaffd7274449b92e4ea5eea) | Executes authenticated child-to-parent withdrawals and messages. |
| ERC20RollupEventInbox proxy | [`0x03ddb6ba53a394c8b88010c4b8b3a8e63436df1d`](https://arbiscan.io/address/0x03ddb6ba53a394c8b88010c4b8b3a8e63436df1d) | Rollup event messages for child initialization. |
| EdgeChallengeManager proxy | [`0x2b0958ba01d9c1475bd22182dd936d0d343db7fb`](https://arbiscan.io/address/0x2b0958ba01d9c1475bd22182dd936d0d343db7fb) | Manages BoLD dispute edges and challenge resolution. |
| UpgradeExecutor proxy | [`0xb610162fadcf2378eed64f83ab991f8eb5266752`](https://arbiscan.io/address/0xb610162fadcf2378eed64f83ab991f8eb5266752) | Governance-authorized execution and rollup upgrades. |
| ProxyAdmin | [`0x7df52a01fa584c26b11b069611d7b7d29d5003e4`](https://arbiscan.io/address/0x7df52a01fa584c26b11b069611d7b7d29d5003e4) | Administers parent bridge and rollup infrastructure proxies. |
| L1OrbitGatewayRouter implementation | [`0xb730db2de60877961dd90d1fbf37830f64616df4`](https://arbiscan.io/address/0xb730db2de60877961dd90d1fbf37830f64616df4) | Parent token gateway routing logic. |
| L1OrbitYbbERC20Gateway implementation | [`0x6d993dfbed58174eb1231a1213e3963b1e8fe5de`](https://arbiscan.io/address/0x6d993dfbed58174eb1231a1213e3963b1e8fe5de) | Standard ERC20 yield-bearing bridge logic. |
| L1OrbitYbbCustomGateway implementation | [`0xa2c0398549960e511bd6f579fb3a932d1e58426a`](https://arbiscan.io/address/0xa2c0398549960e511bd6f579fb3a932d1e58426a) | Custom token yield-bearing bridge logic. |
| MasterVaultFactory implementation | [`0x32675fd3705a4f9f57721cebeee0dbf755b28f91`](https://arbiscan.io/address/0x32675fd3705a4f9f57721cebeee0dbf755b28f91) | Logic for creating underlying-specific master vaults. |
| MasterVault implementation | [`0x3b31cdd315848672ef23c3a5f83509c452846002`](https://arbiscan.io/address/0x3b31cdd315848672ef23c3a5f83509c452846002) | Logic for holding and allocating parent-side bridged assets. |
| L1OrbitGatewayRouter proxy | [`0x6a523739d9d3e794690587c0e643d221b5aeefb0`](https://arbiscan.io/address/0x6a523739d9d3e794690587c0e643d221b5aeefb0) | Live parent token bridge routing entry point. |
| L1OrbitYbbERC20Gateway proxy | [`0x8b072cffb174339a90ec790c68d8eecdf5462a9d`](https://arbiscan.io/address/0x8b072cffb174339a90ec790c68d8eecdf5462a9d) | Live standard-token yield-bearing bridge gateway. |
| L1OrbitYbbCustomGateway proxy | [`0xbcc7a976ae0f413e3570cb68fbdfa4fbca2c996c`](https://arbiscan.io/address/0xbcc7a976ae0f413e3570cb68fbdfa4fbca2c996c) | Live custom-token yield-bearing bridge gateway. |
| MasterVaultFactory proxy | [`0xe8bf43c497b4f312c61de817f89065b6b7b98711`](https://arbiscan.io/address/0xe8bf43c497b4f312c61de817f89065b6b7b98711) | Live master-vault factory and registry entry point. |
| MasterVaultRoles | [`0x70b6ad3fa2bfe038cc447e3e44449871e7ed44ab`](https://arbiscan.io/address/0x70b6ad3fa2bfe038cc447e3e44449871e7ed44ab) | Factory-created access-control registry for master vaults. |
| UpgradeableBeacon (master vault) | [`0x0438c6ff4f9ffa725254147d1465ebfb0252cba6`](https://arbiscan.io/address/0x0438c6ff4f9ffa725254147d1465ebfb0252cba6) | Factory-created beacon pointing to MasterVault implementation. |
| BeaconProxyFactory (master vault) | [`0x097631b30d2007fd9d85c3c3871182e3c38e8a22`](https://arbiscan.io/address/0x097631b30d2007fd9d85c3c3871182e3c38e8a22) | Factory-created deterministic beacon-proxy deployer for master vaults. |
| CurveYieldL1ReverseGateway | [`0xc1c1a534771ac216a40e96c7540b77e6e3910963`](https://arbiscan.io/address/0xc1c1a534771ac216a40e96c7540b77e6e3910963) | Authenticated Arbitrum mint/burn gateway for canonical CurveYield CYDx shares. |
| CurveYieldXTokenExternal (CYDx) | [`0xf8cc3a8dbc3d100a79d2eff4492c7b809837ec0b`](https://arbiscan.io/address/0xf8cc3a8dbc3d100a79d2eff4492c7b809837ec0b) | Arbitrum share representation of canonical CYDx with external fee/exemption functionality. |
| Burner | [`0x1deb3b12b8e6dd2180bacb843ac5e78cc8f16763`](https://arbiscan.io/address/0x1deb3b12b8e6dd2180bacb843ac5e78cc8f16763) | Accumulates CYDx designated for batched canonical destruction. |
| SidechainFreezerV4 | [`0x19ea806bd62cdb7d94fae372cc618381947e4c13`](https://arbiscan.io/address/0x19ea806bd62cdb7d94fae372cc618381947e4c13) | Permanent custody of Arbitrum CYD and CYDx shares; reports frozen balances. |
| ArbitrumFreezerReporterV9 | [`0x6375ac2fe22a5514d782c17008cbb72ee8b1e3a4`](https://arbiscan.io/address/0x6375ac2fe22a5514d782c17008cbb72ee8b1e3a4) | Aggregates sidechain reports and publishes snapshots through the native bridge. |

### Pre-existing shared infrastructure and connected dependencies (18)

These are not newly deployed CurveYield contracts; included to make parent integrations and proxy implementations discoverable. ETH-based factory templates not used by CurveYield's CYD-native rollup are omitted.

| Contract | Address | Purpose |
|---|---|---|
| Governance Safe | [`0x47623c62f281807d615eeb4a2ceee9d97f9d3c49`](https://arbiscan.io/address/0x47623c62f281807d615eeb4a2ceee9d97f9d3c49) | Parent governance and fee-token ownership. |
| LayerZero EndpointV2 | [`0x1a44076050125825900e736c501f859c50fe728c`](https://arbiscan.io/address/0x1a44076050125825900e736c501f859c50fe728c) | Shared LayerZero message endpoint used by freezer reporter. |
| WETH | [`0x82af49447d8a07e3bd95bd0d56f35241523fbab1`](https://arbiscan.io/address/0x82af49447d8a07e3bd95bd0d56f35241523fbab1) | Existing parent WETH asset; inclusion is not evidence of a configured vault or route. |
| RollupCreator | [`0xf5962ad061a1ad6f38f340f5b267b3593cc1cd7b`](https://arbiscan.io/address/0xf5962ad061a1ad6f38f340f5b267b3593cc1cd7b) | Creates Orbit rollup instances. |
| RollupAdminLogic | [`0xab7a44ce7e66963d2116dce74ab63eef88266c82`](https://arbiscan.io/address/0xab7a44ce7e66963d2116dce74ab63eef88266c82) | Rollup administration logic. |
| RollupUserLogic | [`0xedc23dfc7d1e57ec07ea5ff7419634dbae08ed2c`](https://arbiscan.io/address/0xedc23dfc7d1e57ec07ea5ff7419634dbae08ed2c) | Rollup assertions and staking logic. |
| BridgeCreator | [`0xb3ef3ef9015ff876e4ceba6670b00c09635c7e69`](https://arbiscan.io/address/0xb3ef3ef9015ff876e4ceba6670b00c09635c7e69) | Deploys rollup bridge proxies. |
| OneStepProofEntry | [`0x5087a6fd526efd5c6770d94d0c325de0e2a2c44d`](https://arbiscan.io/address/0x5087a6fd526efd5c6770d94d0c325de0e2a2c44d) | One-step fraud proof entry point. |
| EdgeChallengeManager | [`0xcaaa9332f940362aeaaadd1b0a59c229c4fd8f79`](https://arbiscan.io/address/0xcaaa9332f940362aeaaadd1b0a59c229c4fd8f79) | BoLD challenge-manager implementation. |
| UpgradeExecutor | [`0x9149df379237a935cf0658fe54d2325109493cbb`](https://arbiscan.io/address/0x9149df379237a935cf0658fe54d2325109493cbb) | UpgradeExecutor implementation. |
| ValidatorWalletCreator | [`0xb7fe37712e46f28c8f22ec4baa33a09fb8b52bd0`](https://arbiscan.io/address/0xb7fe37712e46f28c8f22ec4baa33a09fb8b52bd0) | Creates validator wallets. |
| DeployHelper | [`0xd5ac692ad897742efe44d54fda338b244fc7cfb6`](https://arbiscan.io/address/0xd5ac692ad897742efe44d54fda338b244fc7cfb6) | Bootstraps deterministic deployment factories on child chains. |
| ERC20Bridge | [`0x0124687d1f2869b0c2335b98ddc7fcf59da2cea1`](https://arbiscan.io/address/0x0124687d1f2869b0c2335b98ddc7fcf59da2cea1) | ERC20 native bridge implementation. |
| SequencerInbox (standard) | [`0xb8594c833f519126b614979867216eb4bae82b6d`](https://arbiscan.io/address/0xb8594c833f519126b614979867216eb4bae82b6d) | Standard sequencer inbox template (alternative to delay-bufferable template). |
| SequencerInbox (delay-bufferable) | [`0xc7feb25d44d87f753c4eccb974426aea8c817f72`](https://arbiscan.io/address/0xc7feb25d44d87f753c4eccb974426aea8c817f72) | Delay-bufferable sequencer inbox template. |
| ERC20Inbox | [`0x02e5bfcf09cc317eddcaca72a1b1265a57197db5`](https://arbiscan.io/address/0x02e5bfcf09cc317eddcaca72a1b1265a57197db5) | ERC20-native inbox implementation. |
| ERC20RollupEventInbox | [`0x2706682dd3bd709b055e0266d98ba380fe22b807`](https://arbiscan.io/address/0x2706682dd3bd709b055e0266d98ba380fe22b807) | ERC20 rollup event inbox implementation. |
| ERC20Outbox | [`0x5128805c5331a3d445b72545d2461b2c3b05218c`](https://arbiscan.io/address/0x5128805c5331a3d445b72545d2461b2c3b05218c) | ERC20-native outbox implementation. |

## CurveYield chain (72)

### Native and yield-bearing bridge (14)

| Contract | Address | Purpose |
|---|---|---|
| ProxyAdmin | [`0xcd01ee483a91177dfd70e4feea4f9dfe150f3078`](https://scan.curveyield.org/address/0xcd01ee483a91177dfd70e4feea4f9dfe150f3078) | Administers child bridge upgradeable proxies. |
| UpgradeExecutor | [`0x34ac1f4e8ae118871e72445360d70e06e98445af`](https://scan.curveyield.org/address/0x34ac1f4e8ae118871e72445360d70e06e98445af) | Implementation for the child bridge upgrade executor. |
| L2GatewayRouter | [`0x63767d13315b0918be5de5f5e1bd574462ffe8c4`](https://scan.curveyield.org/address/0x63767d13315b0918be5de5f5e1bd574462ffe8c4) | Implementation for child token gateway routing. |
| L2ERC20Gateway | [`0xfe786bef58ce39fb4e6154c7c38275a4a71bf922`](https://scan.curveyield.org/address/0xfe786bef58ce39fb4e6154c7c38275a4a71bf922) | Implementation for standard ERC20 bridge escrow/release/mint routing on the child. |
| L2CustomGateway | [`0xc4999c9452fae94083156b22d8229f90336fd4a1`](https://scan.curveyield.org/address/0xc4999c9452fae94083156b22d8229f90336fd4a1) | Implementation for custom token bridge routes. |
| StandardArbERC20 | [`0x94af5729526b718cd20f5b00135803bc728fbb5e`](https://scan.curveyield.org/address/0x94af5729526b718cd20f5b00135803bc728fbb5e) | Implementation for standard bridged ERC20 token instances. |
| UpgradeableBeacon | [`0x4acf365867446c73f7b95a23f8066ec9f80ee9e7`](https://scan.curveyield.org/address/0x4acf365867446c73f7b95a23f8066ec9f80ee9e7) | Holds the standard bridged-token implementation for upgrades. |
| BeaconProxyFactory | [`0xb730db2de60877961dd90d1fbf37830f64616df4`](https://scan.curveyield.org/address/0xb730db2de60877961dd90d1fbf37830f64616df4) | Creates deterministic beacon proxies for bridged tokens. |
| UpgradeExecutor proxy | [`0xa2c0398549960e511bd6f579fb3a932d1e58426a`](https://scan.curveyield.org/address/0xa2c0398549960e511bd6f579fb3a932d1e58426a) | Child bridge upgrade executor proxy. |
| L2GatewayRouter proxy | [`0x32675fd3705a4f9f57721cebeee0dbf755b28f91`](https://scan.curveyield.org/address/0x32675fd3705a4f9f57721cebeee0dbf755b28f91) | Child token bridge gateway router proxy. |
| L2ERC20Gateway proxy | [`0x3b31cdd315848672ef23c3a5f83509c452846002`](https://scan.curveyield.org/address/0x3b31cdd315848672ef23c3a5f83509c452846002) | Child standard ERC20 gateway proxy. |
| L2CustomGateway proxy | [`0x6a523739d9d3e794690587c0e643d221b5aeefb0`](https://scan.curveyield.org/address/0x6a523739d9d3e794690587c0e643d221b5aeefb0) | Child custom token gateway proxy. |
| ArbMulticall2 | [`0xd3554fde56c0ba78a05abb54d3b002d16e5b43b1`](https://scan.curveyield.org/address/0xd3554fde56c0ba78a05abb54d3b002d16e5b43b1) | Batches read-only contract calls for clients. |
| WETH9 (wCYD) | [`0xd9b468e3c5ef0f43882d6f7f3c92d3e1e5eaacdf`](https://scan.curveyield.org/address/0xd9b468e3c5ef0f43882d6f7f3c92d3e1e5eaacdf) | Wraps native CYD into an ERC20-compatible wCYD token. |

### Deterministic infrastructure (4)

| Contract | Address | Purpose |
|---|---|---|
| DeterministicDeploymentProxy | [`0x4e59b44847b379578588920ca78fbf26c0b4956c`](https://scan.curveyield.org/address/0x4e59b44847b379578588920ca78fbf26c0b4956c) | Deterministic CREATE2 contract deployment helper. |
| ERC1820Registry | [`0x1820a4b7618bde71dce8cdc73aab6c95905fad24`](https://scan.curveyield.org/address/0x1820a4b7618bde71dce8cdc73aab6c95905fad24) | Standard ERC1820 interface registry. |
| SingletonFactory | [`0xce0042b868300000d44a59004da54a005ffdcf9f`](https://scan.curveyield.org/address/0xce0042b868300000d44a59004da54a005ffdcf9f) | ERC2470 deterministic deployment factory. |
| Zoltu Deployment Proxy | [`0x7a0d94f55792c434d74a40883c6ed8545e406d12`](https://scan.curveyield.org/address/0x7a0d94f55792c434d74a40883c6ed8545e406d12) | Deterministic deployment infrastructure. |

### Safe governance (10)

| Contract | Address | Purpose |
|---|---|---|
| SafeL2 | [`0x76667330c237fb40f28d74563cdaaae4b06c23ec`](https://scan.curveyield.org/address/0x76667330c237fb40f28d74563cdaaae4b06c23ec) | L2-optimized multisignature wallet singleton. |
| Safe | [`0x639245e8476e03e789a244f279b5843b9633b2e7`](https://scan.curveyield.org/address/0x639245e8476e03e789a244f279b5843b9633b2e7) | Standard multisignature wallet singleton. |
| SafeProxyFactory | [`0xd9d2ba03a7754250fdd71333f444636471cacbc4`](https://scan.curveyield.org/address/0xd9d2ba03a7754250fdd71333f444636471cacbc4) | Creates Safe wallet proxies. |
| CompatibilityFallbackHandler | [`0xcb4a8d3609a7cca2d9c063a742f75c899bf2f7b5`](https://scan.curveyield.org/address/0xcb4a8d3609a7cca2d9c063a742f75c899bf2f7b5) | Provides compatibility and signature-validation fallback methods for Safe wallets. |
| MultiSendCallOnly | [`0x32228ddea8b9a2bd7f2d71a958ff241d79ca5eec`](https://scan.curveyield.org/address/0x32228ddea8b9a2bd7f2d71a958ff241d79ca5eec) | Batches CALL operations for Safe execution. |
| MultiSend | [`0x7b21bbdbde8d01df591fdc2dc0be9956dde1e16c`](https://scan.curveyield.org/address/0x7b21bbdbde8d01df591fdc2dc0be9956dde1e16c) | Batches Safe CALL and DELEGATECALL operations. |
| CreateCall | [`0x8bbcae989a0bdf15c8e783357a0e5848e36233d0`](https://scan.curveyield.org/address/0x8bbcae989a0bdf15c8e783357a0e5848e36233d0) | Safe helper for contract creation. |
| SignMessageLib | [`0x309c7b0a0d2f250be322739753386911e1187c4e`](https://scan.curveyield.org/address/0x309c7b0a0d2f250be322739753386911e1187c4e) | Safe message-signing helper library. |
| SimulateTxAccessor | [`0xb59bd9861a97f9c309b7b73338503507580625d2`](https://scan.curveyield.org/address/0xb59bd9861a97f9c309b7b73338503507580625d2) | Safe transaction simulation helper. |
| SafeProxy (Governance Safe) | [`0xd4ccba698f6a668419c50e04827d26ddd1d67da0`](https://scan.curveyield.org/address/0xd4ccba698f6a668419c50e04827d26ddd1d67da0) | CurveYield governance wallet; delegates to the Safe singleton. |

### DEX (26)

| Contract | Address | Purpose |
|---|---|---|
| Permit2 | [`0x000000000022d473030f116ddee9f6b43ac78ba3`](https://scan.curveyield.org/address/0x000000000022d473030f116ddee9f6b43ac78ba3) | Shared ERC20 allowance and signature-transfer manager. |
| CurveYieldBootstrapAuthorizer | [`0x876a56e39e51b4b9734d9798c33bfb186d15d766`](https://scan.curveyield.org/address/0x876a56e39e51b4b9734d9798c33bfb186d15d766) | Initial DEX deployment permissions and bootstrap authorization. |
| ProtocolFeeController | [`0x637878063f97ae5901f907ceb77bdf0cd1011d9f`](https://scan.curveyield.org/address/0x637878063f97ae5901f907ceb77bdf0cd1011d9f) | Controls protocol fee accounting for the DEX. |
| VaultAdmin | [`0xcce2862aed7f2248063c3dcf6906582166c2b6ca`](https://scan.curveyield.org/address/0xcce2862aed7f2248063c3dcf6906582166c2b6ca) | Administrative portion of DEX vault logic. |
| VaultExtension | [`0x1161c47629f30c904547d259fb4bb92e10169651`](https://scan.curveyield.org/address/0x1161c47629f30c904547d259fb4bb92e10169651) | Extended DEX vault functionality. |
| Vault | [`0xe49a63067768d6ecf4b607ef54b4eaf5d22ab7db`](https://scan.curveyield.org/address/0xe49a63067768d6ecf4b607ef54b4eaf5d22ab7db) | Central DEX custody, settlement and pool accounting. |
| TimelockAuthorizer | [`0x6da1203d4b1edc187345b0cf6ee9b5731d407e34`](https://scan.curveyield.org/address/0x6da1203d4b1edc187345b0cf6ee9b5731d407e34) | Role-based DEX permissions with delayed execution. |
| Router | [`0xb1383718b657418cd4be4c973e9a68dc79d6a3a2`](https://scan.curveyield.org/address/0xb1383718b657418cd4be4c973e9a68dc79d6a3a2) | DEX swaps and liquidity operations. |
| CompositeLiquidityRouter | [`0x76b398e7beeb2d36b9fb858312af70b2a7eca0f3`](https://scan.curveyield.org/address/0x76b398e7beeb2d36b9fb858312af70b2a7eca0f3) | Multi-step and composite liquidity operations. |
| BalancerContractRegistry | [`0x9ceea30b24cfb9fb488b550079d6276a524cdaee`](https://scan.curveyield.org/address/0x9ceea30b24cfb9fb488b550079d6276a524cdaee) | Registry of DEX contract addresses and aliases. |
| ReClammPoolHelper | [`0xa1e91c183018012a398fc69b9ab351f47b862f33`](https://scan.curveyield.org/address/0xa1e91c183018012a398fc69b9ab351f47b862f33) | ReClamm pool calculation and integration helpers. |
| CurveYieldVolumeFeeController | [`0x1743f992d02c7d6b6dc8c2bbef7fa8a4a59f77a4`](https://scan.curveyield.org/address/0x1743f992d02c7d6b6dc8c2bbef7fa8a4a59f77a4) | Controls volume-dependent swap fees. |
| CurveYieldHookInfrastructure | [`0x6ae0e23bd8008c5e2db23372b0eff3db1941ec43`](https://scan.curveyield.org/address/0x6ae0e23bd8008c5e2db23372b0eff3db1941ec43) | Shared infrastructure for DEX hook execution. |
| CurveYieldMevVolumeHookV14 | [`0x4b687167254ea9dfaa5f11491eefaf317b8b49b7`](https://scan.curveyield.org/address/0x4b687167254ea9dfaa5f11491eefaf317b8b49b7) | MEV protection and volume-dependent fee hook. |
| CurveYieldStableSurgeVolumeHookV14 | [`0xfe8d2ba5eacdeafddd17e6b686f8842d880d2a1a`](https://scan.curveyield.org/address/0xfe8d2ba5eacdeafddd17e6b686f8842d880d2a1a) | Stable-pool surge and volume fee hook. |
| CurveYieldBatchRouter | [`0x904d1f26a36d04ea8c880d02c6255b0398f4342d`](https://scan.curveyield.org/address/0x904d1f26a36d04ea8c880d02c6255b0398f4342d) | Batched DEX swap and settlement routing. |
| WeightedPoolFactory | [`0x049957f9b4d2e3a1eccdc29fdb9713b9facf3111`](https://scan.curveyield.org/address/0x049957f9b4d2e3a1eccdc29fdb9713b9facf3111) | Creates weighted liquidity pools. |
| StablePoolFactory | [`0xf7839bbd4fd85eaf5124f74611dd7cb00181c608`](https://scan.curveyield.org/address/0xf7839bbd4fd85eaf5124f74611dd7cb00181c608) | Creates stable liquidity pools. |
| ReClammPoolFactory | [`0xe998a9ccac519aa52bcba9e3b768602c80e36d55`](https://scan.curveyield.org/address/0xe998a9ccac519aa52bcba9e3b768602c80e36d55) | Creates rebalancing concentrated-liquidity pools. |
| TimelockAuthorizerExecutor | [`0x10d76ad6c6a5d7254b6bc018067c6d2e952be346`](https://scan.curveyield.org/address/0x10d76ad6c6a5d7254b6bc018067c6d2e952be346) | Executes authorized scheduled DEX operations. |
| WeightedPoolFactory creation-code data 1 | [`0xa8376701104ccbdce5019e6432c94c0701bdb90f`](https://scan.curveyield.org/address/0xa8376701104ccbdce5019e6432c94c0701bdb90f) | Stores factory creation bytecode in a separately deployed code-data contract. |
| WeightedPoolFactory creation-code data 2 | [`0x4e142c808c5c52a5aecc5cb52f4257d034128a9d`](https://scan.curveyield.org/address/0x4e142c808c5c52a5aecc5cb52f4257d034128a9d) | Stores factory creation bytecode in a separately deployed code-data contract. |
| StablePoolFactory creation-code data 1 | [`0x411f88157cc0b7db7de2569d4ab94d608be2f958`](https://scan.curveyield.org/address/0x411f88157cc0b7db7de2569d4ab94d608be2f958) | Stores factory creation bytecode in a separately deployed code-data contract. |
| StablePoolFactory creation-code data 2 | [`0xd98910e33fb7398ab2caa5c8706b66fc87a1a8f1`](https://scan.curveyield.org/address/0xd98910e33fb7398ab2caa5c8706b66fc87a1a8f1) | Stores factory creation bytecode in a separately deployed code-data contract. |
| ReClammPoolFactory creation-code data 1 | [`0x297f25a542ddc4bbc087a77eb6c9bc626d1ce015`](https://scan.curveyield.org/address/0x297f25a542ddc4bbc087a77eb6c9bc626d1ce015) | Stores factory creation bytecode in a separately deployed code-data contract. |
| ReClammPoolFactory creation-code data 2 | [`0xe7b462ac89f5cd70a96073dcc813fa9fdb5d6a66`](https://scan.curveyield.org/address/0xe7b462ac89f5cd70a96073dcc813fa9fdb5d6a66) | Stores factory creation bytecode in a separately deployed code-data contract. |

### Lending markets (14)

| Contract | Address | Purpose |
|---|---|---|
| Morpho | [`0x33d0fc6db3f50a4f0133817a59cedea639d0c942`](https://scan.curveyield.org/address/0x33d0fc6db3f50a4f0133817a59cedea639d0c942) | Core isolated lending and borrowing markets. |
| CurveYieldMorphoOwnerV3 | [`0xd9a75f28a92d929853872c606097e7050890f35a`](https://scan.curveyield.org/address/0xd9a75f28a92d929853872c606097e7050890f35a) | Governance and management of Morpho markets. |
| CurveYieldMorphoFeeSplitterV3 | [`0x304bbd0ac28e2c36c2e842a9680dc4193f4cc514`](https://scan.curveyield.org/address/0x304bbd0ac28e2c36c2e842a9680dc4193f4cc514) | Splits and routes Morpho-related fees. |
| AdaptiveCurveIrm | [`0xc9d3fd00fc1e75d1eda5af2e559dc7256a655880`](https://scan.curveyield.org/address/0xc9d3fd00fc1e75d1eda5af2e559dc7256a655880) | Adaptive utilization-based lending interest rate model. |
| CurveYieldOmniIRMFactoryV2 | [`0x82bbd94c85096dc1b0d641f43d4171fb56c17172`](https://scan.curveyield.org/address/0x82bbd94c85096dc1b0d641f43d4171fb56c17172) | Deploys configurable Omni interest-rate models. |
| VaultV2Factory | [`0x6a1ba08a8ba3e470e9827511bfcfc58d8df912b1`](https://scan.curveyield.org/address/0x6a1ba08a8ba3e470e9827511bfcfc58d8df912b1) | Deploys Morpho Vault V2 instances. |
| CurveYieldProtectedVaultFactory | [`0xf908a90a9e9a8e904ee884b82521e34996316373`](https://scan.curveyield.org/address/0xf908a90a9e9a8e904ee884b82521e34996316373) | Deploys protected lending vaults. |
| CurveYieldOmniAdapterDeployerV8 | [`0x7f45011a0d3856fc1edd8713e5be1460845620fe`](https://scan.curveyield.org/address/0x7f45011a0d3856fc1edd8713e5be1460845620fe) | Deploys adapters for Omni lending/vault integration. |
| OmniIRM creation-code store 0 | [`0xbca16e255459997a7f522ab731c9b9291be67073`](https://scan.curveyield.org/address/0xbca16e255459997a7f522ab731c9b9291be67073) | Stores factory creation bytecode in a separately deployed code-data contract. |
| OmniIRM creation-code store 1 | [`0x2214a2e548b3c7e1ac22b5178e0d83ee383589c3`](https://scan.curveyield.org/address/0x2214a2e548b3c7e1ac22b5178e0d83ee383589c3) | Stores factory creation bytecode in a separately deployed code-data contract. |
| OmniIRM creation-code store 2 | [`0x70d4bf91b915fe31212dd6e547daf9bfae6a5a72`](https://scan.curveyield.org/address/0x70d4bf91b915fe31212dd6e547daf9bfae6a5a72) | Stores factory creation bytecode in a separately deployed code-data contract. |
| OmniIRM creation-code store 3 | [`0xdec2d0a417b96ffca7dd88881cc37dbb2b7ded6b`](https://scan.curveyield.org/address/0xdec2d0a417b96ffca7dd88881cc37dbb2b7ded6b) | Stores factory creation bytecode in a separately deployed code-data contract. |
| OmniIRM creation-code store 4 | [`0x6d89694abb2f591e9fe2698791fea5c6941980d8`](https://scan.curveyield.org/address/0x6d89694abb2f591e9fe2698791fea5c6941980d8) | Stores factory creation bytecode in a separately deployed code-data contract. |
| OmniIRM creation-code store 5 | [`0x6d4e440021f21f295936584644806bc1d0e0bf49`](https://scan.curveyield.org/address/0x6d4e440021f21f295936584644806bc1d0e0bf49) | Stores factory creation bytecode in a separately deployed code-data contract. |

### Canonical CYDx and freezer (4)

| Contract | Address | Purpose |
|---|---|---|
| CurveYieldXToken (canonical CYDx) | [`0xb63c69d13f3a3eeb44ae1a2aa4e2e0cb37c32ac4`](https://scan.curveyield.org/address/0xb63c69d13f3a3eeb44ae1a2aa4e2e0cb37c32ac4) | Canonical wCYD-backed share vault, rewards, fees and authenticated bridge share burn; canonical source of share valuation. |
| CurveYieldL2ReverseGateway | [`0xeb5e92c354d9099c39a75ca988e18bb788ccae74`](https://scan.curveyield.org/address/0xeb5e92c354d9099c39a75ca988e18bb788ccae74) | Escrows canonical CYDx shares on CurveYield and releases or burns them through authenticated reverse bridge messages. |
| CurveYieldFreezerReporterV9 | [`0x679ae9ea711f56d47c3d82232ab1b94be01d9b84`](https://scan.curveyield.org/address/0x679ae9ea711f56d47c3d82232ab1b94be01d9b84) | Receives authenticated Arbitrum aggregate freezer snapshots and exposes remote balances and supply to MegaFreezer. |
| MegaFreezerV8 | [`0x87b0f750e4251295a52152d3305d62ce8936fe4d`](https://scan.curveyield.org/address/0x87b0f750e4251295a52152d3305d62ce8936fe4d) | Permanent local custody and global frozen CYD/CYDx accounting; aggregates remote reports and canonical share valuation. |

## Evidence and maintenance

- Parent rollup creation: [Arbiscan transaction](https://arbiscan.io/tx/0xabb7581e7f5bb52df572ceeb6e1860cbb3dba8af935dc907ee7a15256d8e865b); [original launch config](../bridge/config-v100.json); [bridge deployment runner](../bridge/deploy-direct-ybb-v10.js).
- Parent CYDx suite: [reverse gateway](https://arbiscan.io/tx/0x6251913c5bc53f85134036a2cc7cbf1942b9fffb96232f296ea1db196cf2c2f0), [CYDx](https://arbiscan.io/tx/0x8d87be116d98ba7f9620b141b0e9adf57f1db2230ac6cbf19cae06fa8828184a), [Burner](https://arbiscan.io/tx/0xb1e83adadad1b7cf04a52ec7e83691e28762f3f20243491ffb01c1a32378a5dd), [freezer](https://arbiscan.io/tx/0xa6c1ecb71b3437a35d54e9c111ce0821f287236d3a01d51a448bddf9dfc390fc), [reporter](https://arbiscan.io/tx/0xec863269aef4fdbba7b2cb8ab2d8e77322b69a232a3dcf860ea71b43038425f9).
- Child CYDx suite successful creation receipts: block 128 [CYDx](https://scan.curveyield.org/tx/0x9b13a2d5cfa538dfb715ca9501113089f092801896965f6d56cb02226322be57), block 129 [reverse gateway](https://scan.curveyield.org/tx/0xb22cb0613e2a31467162c8b27e11045a6e798a18702b4dfc709dec3c816655e2), block 130 [reporter](https://scan.curveyield.org/tx/0x215097f9f54996c1e52a2c9fec40ae0c5ec03af4c81f7f013d484934ebf8883f), block 131 [MegaFreezer](https://scan.curveyield.org/tx/0xcbf514503ff9ae965eece4f6a96749735b9dabec910bc573c786c7976660f509). Configuration evidence: block 132 [Safe transaction](https://scan.curveyield.org/tx/0xa5dc362982db48c2258d04f542ff1a93668ad0073d51d8186ea7330b9054eb36).
- Parent master vault child discovery: indexed internal creation history for MasterVaultFactory proxy plus live `rolesRegistry()`, `beaconProxyFactory()`, `beacon()` and `implementation()` readbacks. The three internal contracts had no publicly verified source when checked during this registry review; they are additional to the 25 previously inspected deployments.
- Child source records: [scanner verification evidence](../scan/verified/), [recovery verification request](../scan/verification-requests/recovery-reverify-v1.json), [scanner handoff](../scan/launch-handoff-v4.md), [CYDx integration design](dvn-data-relay-v8.md).
- When recording future deployments, confirm chain ID, successful receipt, actual contract address and purpose; add the new contract to the next version of this directory, retaining historical versions and the original receipt evidence. Update the root README link. This is documentation maintenance, not a deployment or acceptance gate.
