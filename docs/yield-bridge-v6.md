# CurveYield Yield Bridge — design v6

## Decision and scope

Use the Apache-2.0 Arbitrum native Yield Bridge at upstream commit `353bdb157f5b0e0300397406b140866782dfb183`, linked as `bridge/upstream`. The source is unmodified, and the complete upstream history/dependency information remains available through its pinned checkout. This is a pinned upstream integration baseline, not a separate hosted GitHub fork. The existing project configuration lives in `bridge/config-v6.json`. No new Solidity implementation, compilation, test, strategy allocation, funding, or deployment is claimed.

Source: [pinned upstream](https://github.com/OffchainLabs/token-bridge-contracts/tree/353bdb157f5b0e0300397406b140866782dfb183); [official Yield Bridge documentation](https://docs.arbitrum.io/launch-arbitrum-chain/deploy/yield-bridge). Upstream uses Apache-2.0. Katana/Agglayer Vault Bridge source-available license limits production use; its source is not copied.

## Architecture and custody

Parent Arbitrum chain: router -> authenticated standard or custom YBB gateway -> per-asset MasterVault -> selected ERC-4626 sub-vault plus idle balance. Child Nitro chain: existing canonical gateway/router and non-rebasing token. Parent gateway retains vault shares backing child tokens; retryable messages mint child tokens in the amount of shares acquired. Withdrawal burns child tokens, authenticates the outbox message and transfers the parent vault shares to the recipient; the recipient redeems through MasterVault separately. No additional message bridge, relayer, mint authority, custody token or accounting system. The share is normally redeemable at par, but can fall below par if the strategy loses money. If liquidity is insufficient redemption may revert; holding the shares preserves the redemption claim.

For an ETH-gas chain, the correct templates are L1YbbERC20Gateway and L1YbbCustomGateway, not the ERC20-fee-token L1Orbit variants. The upstream creator deploys the standard WETH gateway on ETH-gas chains; that gateway unwraps parent WETH and transfers ETH as child call value. Yield-bearing parent WETH is now a mandatory feature. Keep native ETH as gas and route parent WETH through the native yield-bearing ERC20 gateway instead; the child representation is a distinct claim on parent WETH MasterVault shares, not a local wrap/unwrap token. See the mandatory WETH routing specification below. 

## Consolidation ledger

| Responsibility | Authoritative implementation | Disposition and justification |
|---|---|---|
| Token routing and mint/burn messaging | Canonical router, paired gateways, Inbox/Outbox | Retain; distinct cross-domain authority and authentication. |
| Parent escrow and share amount | AbsYbbGateway + MasterVault | Retain; the received asset amount and shares minted are different accounting effects, especially in loss conditions. |
| Per-asset vault creation | MasterVaultFactory + existing beacon proxy factory | Retain; deterministic address, initialization, separate asset custody and lifecycle. No second CurveYield factory. |
| DefaultSubVault | Per-vault zero-yield ERC-4626 | Retain baseline; ensures valid sub-vault configuration before a strategy is selected. Removing requires separate compatibility analysis. |
| Shared and per-vault roles | MasterVaultRoles and MasterVault | Retain; scopes differ. No extra CurveYield controller or duplicate role registry. |
| Strategy allocation and fees | MasterVault | Retain; source contains cooldown, min rebalance size, exchange-rate bounds, asset matching, pause and loss-aware share conversion. No duplicate accounting. |
| ERC-4626 strategy | Existing externally selected vault | Reuse; no new yield engine. One active sub-vault per asset, full unwind before migration. |
| Child deployment | L1AtomicTokenBridgeCreator / L1TokenBridgeRetryableSender / L2AtomicTokenBridgeFactory | Retain; handles proxy initialization, message ordering and deterministic deployments. Not equivalent to the optional core-rollup utility factories deferred earlier. |

No security guard or accounting method deleted. Runtime byte size and gas impact not measured. A minimal integration changes configuration only until an observed compatibility problem requires a source modification.

## Initial configuration

Testnet 7733 on Arbitrum Sepolia; mainnet 7333 on Arbitrum One (not deployed). ETH native gas. WETH is a required yield-bearing asset; USDC, USDT and WBTC remain candidates. No market is activated. Zero target strategy allocation initially, 100% idle; no selected strategy or beneficiary address until confirmed. Standard ERC20 only; underlying fee-on-transfer/rebasing not supported. Sub-vault must use same asset, have ERC4626-compatible preview and redemption behavior, no deposit/withdrawal fees and no manipulable exchange rate. Existing CurveYield products with entry/exit fees or restricted withdrawals are not automatically eligible. Upstream takes 100% of surplus above par as performance fees and sends them to the configured beneficiary; no additional user charge or guaranteed yield. Initial naming proposal CurveYield / cy prefix is not finalized and must be configured before first child mint. Retain the upstream role hierarchy with scoped operators; exact treasury, strategy, reserve and keeper settings to be confirmed.

## Deployment compatibility and next engineering step

The existing Sepolia token-bridge creator candidate 0x56C486D3786fA26cc61473C499A36Eb9CC1FbD8E responds to l1Weth() and gasLimitForL2FactoryDeployment() (6,000,000); ybbL1Templates() reverted on 2026-11-27. That does not prove support for createYbbTokenBridge. Locate and verify a compatible audited YBB creator and template addresses, or prepare the upstream YBB creator deployment using official source and dependency lockfile. Do not call ordinary createTokenBridge for the intended YBB deployment. Verify the current active rollup has no preexisting token bridge, determine both parent and child retryable cost with actual child RPC, and obtain authorization before any deployment. Separate compile-only baseline and proposed acceptance checks (deposit/withdraw, losses, liquidity, yield, roles and cross-chain replay protection) are not performed here. No tests are added or run without authorization.

The Watchtower qualification for active 7733 separately passed: workflow 46071346350, 18.107s readiness after poll began, seven idle memory samples 17.28–18.12 MiB, 0.53–0.67% CPU, zero-address transaction sender and wallet, strategy watchtower. Evidence artifact 15232384261. This is short-duration idle validation, not active staking or bridge readiness. First batch publication and sequencer provisioning remain pending.

## Mandatory yield-bearing WETH — user decision

Parent-chain WETH must be escrowed in the yield-bearing MasterVault and invested in a qualified WETH-denominated ERC-4626 sub-vault when allocation is enabled. The child ERC20 claim is non-rebasing, normally redeemable at par subject to losses and liquidity; surplus yield goes to the treasury under the existing upstream model. Native child ETH remains the gas token. Child native ETH wrapping is not a claim on this WETH MasterVault and must not be conflated with the yield-backed token. Suggested symbol cyWETH is not a final naming decision. The user has not selected the specific WETH strategy or allocation percentage.

### Minimal route, source-reviewed

Prefer reusing L1YbbERC20Gateway and L2ERC20Gateway. L1GatewayRouter.setGateways is the existing owner-controlled token-route mechanism and sends the corresponding child router update; L1ERC20Gateway.calculateL2TokenAddress provides the deterministic child token address. L1ArbitrumGateway._outboundTransferCustomRefund requires the router as caller. Configure parent WETH for the YBB standard gateway before any public WETH deposits, and confirm both routers, child token metadata and gateway mint/burn bindings. No bespoke WETH vault or third-party message bridge is needed by this candidate. If the standard route is incompatible with deployment/registry tooling, evaluate the existing YBB custom gateway pair with a distinct child token; do not introduce a new gateway unless an actual gap is established.

The ordinary WETH gateway is not interchangeable with YBB: L1WethGateway.outboundEscrowTransfer unwraps WETH, then createOutboundTxCustomRefund sends native ETH as child call value; L2WethGateway and aeWETH implement different custody/unwrap semantics. Retain native ETH handling and do not identify the old child WETH token with the new share-backed token. Before enabling deposits, check that the old gateway is not the public canonical route for parent WETH, that withdrawals use the correct matching gateway, and that no preexisting WETH obligations are stranded. Preserve native wrapper functionality separately. No modifications to those contracts or removal of authorization checks are proposed.

Source references (pinned commit 353bdb157f5b0e0300397406b140866782dfb183): contracts/tokenbridge/ethereum/gateway/L1GatewayRouter.sol (setGateways, _setGateways); L1ArbitrumGateway.sol (_outboundTransferCustomRefund); L1ERC20Gateway.sol (calculateL2TokenAddress); L1WethGateway.sol (outboundEscrowTransfer, createOutboundTxCustomRefund); AbsYbbGateway.sol (escrow); contracts/tokenbridge/arbitrum/gateway/L2ERC20Gateway.sol and L2WethGateway.sol. No bytecode or gas savings measured. Route feasibility is source-based and not yet proven by compilation or cross-chain operation. Existing creator YBB capability remains unresolved. Strategy and initial allocation remain unset; default 100% idle pending selection and qualification. No tests or deployment performed.

## Native gas token — confirmed CYD design

Mainnet chain 7333 on Arbitrum One uses CurveYield (CYD), a standard mintable ERC-20 with an immutable maximum mint cap of 1,000,000,000,000 whole tokens. Use 18 decimals as the proposed Nitro-compatible implementation default. No transfer tax, transfer burn, rebase or restrictive transfer hooks on CYD. The initial mint amount, exact mint-authority address and initial price are not selected. Treat the cap as a lifetime issuance ceiling (recommended conservative interpretation; if burning is ever added, it must not silently reopen issuance capacity). Do not independently mint child native balances; use the canonical ERC20 native bridge. Active testnet 7733 remains ETH-based.

For reimbursement of ETH-denominated parent-chain posting costs, initially use an owner-adjustable fee-token pricer. Later use the ETH/CYD pool as the price source. The parent-chain pool address, oracle methodology, observation window, liquidity requirements, decimals and exact Nitro pricer ABI are pending verification and configuration. Do not use a manipulable instantaneous spot quote. Select owner and initial rate before deployment; do not assume a 1:1 exchange rate. Preserve the ability to transition the pricing source without altering the native token's supply or transfer semantics, subject to verified upstream configuration.

## Wrapped CYD — selected XToken design

Use the supplied CurveYield_XToken_v1(1).zip, SHA-256 d31952712905b163f3c6e05fce99438eb3f0bdede5ba31c40b5af0db03c859e3, as the source baseline. Its src/CurveYieldXToken.sol accepts an ERC-20 asset in its constructor; asset() returns that token and totalAssets() reads its ERC-20 balance. It has ERC-4626 deposit/mint/withdraw/redeem methods, configurable transfer and withdrawal tax/burn, ordered paths, and payable requestExemption(from,to) with configurable fee, delay and duration. Preserve the supplied exemption behavior rather than introducing a separate escrow-based delayed transfer mechanism. Native CYD itself remains untaxed.

For ERC-4626 interoperability, the selected backing is wCYD, a standard 1:1 wrapped-native CYD ERC-20 (proposed display name Wrapped CurveYield); convenience native deposit/redemption may be added to XToken subject to implementation review. XToken shares are not the native gas currency and their redemption rate can appreciate through share burns; they are not guaranteed to trade at 1:1 with CYD. The selected XToken share symbol is wCYDx (proposed display name Wrapped CurveYield X). Fees and exemption settings remain unspecified. No separate wrapped token deployment, compilation, tests or issuance performed. The native fee token itself is excluded from the YBB ERC20 gateways; retain mandatory separate yield-bearing WETH.

