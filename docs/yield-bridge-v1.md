# CurveYield Yield Bridge — design v1

## Decision and scope

Use the Apache-2.0 Arbitrum native Yield Bridge at upstream commit `353bdb157f5b0e0300397406b140866782dfb183`, linked as `bridge/upstream`. The source is unmodified, and the complete upstream history/dependency information remains available through its pinned checkout. This is a pinned upstream integration baseline, not a separate hosted GitHub fork. The existing project configuration lives in `bridge/config-v1.json`. No new Solidity implementation, compilation, test, strategy allocation, funding, or deployment is claimed.

Source: [pinned upstream](https://github.com/OffchainLabs/token-bridge-contracts/tree/353bdb157f5b0e0300397406b140866782dfb183); [official Yield Bridge documentation](https://docs.arbitrum.io/launch-arbitrum-chain/deploy/yield-bridge). Upstream uses Apache-2.0. Katana/Agglayer Vault Bridge source-available license limits production use; its source is not copied.

## Architecture and custody

Parent Arbitrum chain: router -> authenticated standard or custom YBB gateway -> per-asset MasterVault -> selected ERC-4626 sub-vault plus idle balance. Child Nitro chain: existing canonical gateway/router and non-rebasing token. Parent gateway retains vault shares backing child tokens; retryable messages mint child tokens in the amount of shares acquired. Withdrawal burns child tokens, authenticates the outbox message and transfers the parent vault shares to the recipient; the recipient redeems through MasterVault separately. No additional message bridge, relayer, mint authority, custody token or accounting system. The share is normally redeemable at par, but can fall below par if the strategy loses money. If liquidity is insufficient redemption may revert; holding the shares preserves the redemption claim.

For an ETH-gas chain, the correct templates are L1YbbERC20Gateway and L1YbbCustomGateway, not the ERC20-fee-token L1Orbit variants. The upstream creator uses the standard WETH gateway on ETH-gas chains; native ETH and canonical WETH are not automatically invested. To offer yield-bearing WETH, evaluate a distinct explicitly named asset/gateway without changing native ETH or the standard WETH route. Do not promise yield on all ETH deposits. 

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

Testnet 7733 on Arbitrum Sepolia; mainnet 7333 on Arbitrum One (not deployed). ETH native gas. USDC, USDT, WBTC and WETH are candidate assets, not activated markets. Zero target strategy allocation initially, 100% idle; no selected strategy or beneficiary address until confirmed. Standard ERC20 only; underlying fee-on-transfer/rebasing not supported. Sub-vault must use same asset, have ERC4626-compatible preview and redemption behavior, no deposit/withdrawal fees and no manipulable exchange rate. Existing CurveYield products with entry/exit fees or restricted withdrawals are not automatically eligible. Upstream takes 100% of surplus above par as performance fees and sends them to the configured beneficiary; no additional user charge or guaranteed yield. Initial naming proposal CurveYield / cy prefix is not finalized and must be configured before first child mint. Retain the upstream role hierarchy with scoped operators; exact treasury, strategy, reserve and keeper settings to be confirmed.

## Deployment compatibility and next engineering step

The existing Sepolia token-bridge creator candidate 0x56C486D3786fA26cc61473C499A36Eb9CC1FbD8E responds to l1Weth() and gasLimitForL2FactoryDeployment() (6,000,000); ybbL1Templates() reverted on 2026-11-27. That does not prove support for createYbbTokenBridge. Locate and verify a compatible audited YBB creator and template addresses, or prepare the upstream YBB creator deployment using official source and dependency lockfile. Do not call ordinary createTokenBridge for the intended YBB deployment. Verify the current active rollup has no preexisting token bridge, determine both parent and child retryable cost with actual child RPC, and obtain authorization before any deployment. Separate compile-only baseline and proposed acceptance checks (deposit/withdraw, losses, liquidity, yield, roles and cross-chain replay protection) are not performed here. No tests are added or run without authorization.

The Watchtower qualification for active 7733 separately passed: workflow 46071346350, 18.107s readiness after poll began, seven idle memory samples 17.28–18.12 MiB, 0.53–0.67% CPU, zero-address transaction sender and wallet, strategy watchtower. Evidence artifact 15232384261. This is short-duration idle validation, not active staking or bridge readiness. First batch publication and sequencer provisioning remain pending.
