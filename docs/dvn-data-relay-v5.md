# CurveYield DVN — aggregated frozen balances and canonical supply ABI v5

Extends [v4](dvn-data-relay-v4.md) with a separate authenticated canonical CYD supply report. All unchanged transport, source ABI, units, DVN requirements and native-bridge preservation remain as specified in [v2](dvn-data-relay-v2.md). Remote-chain tracking remains exclusively in the receiver; the owner requires separate aggregated wCYD and wCYDx totals, with their final addition performed only by MegaFreezer.

## Remote Freezer source ABI (unchanged)

    function frozenBalances() external view returns (
        uint256 frozenWCYD,
        uint256 frozenWCYDxAssets
    );

The remote source returns the frozen wCYD amount first, frozen wCYDx CYD-equivalent assets second, both in 18-decimal units. The wire payload remains abi.encode(frozenWCYD, frozenWCYDxAssets), 64 bytes. No remote Freezer source address is needed to fix this interface.

## Canonical supply report

Only the original CYD token on Arbitrum One (EVM chain ID 42161, address `0xcd01ee483a91177dfd70e4feea4f9dfe150f3078`) provides issuance. Its `totalSupply()` is read directly by the sender. The supply payload is `abi.encode(uint256 supply)` (32 bytes), distinct from the unchanged 64-byte Freezer balance snapshot. The same OApp sender exposes `quoteSupply(bytes)` and payable `sendSupply(bytes)`. Neither accepts caller-supplied supply values. Both supply operations revert outside Arbitrum One.

The receiver is constructed with the canonical Arbitrum pathway EID (not EVM chain ID); no unofficial EID is presumed. Only the authenticated peer configured for that EID may provide a 32-byte supply report. Supply has an independent per-peer nonce high-water mark, and changing/removing the canonical peer invalidates the supply until another valid report arrives. Other chains cannot contribute to this total. Zero issuance is distinct from an uninitialized report.

## CurveYield receiver: sole MegaFreezer-facing interface

    interface IFreezerReporter {
        function frozenBalances() external view returns (
            uint256 totalFrozenWCYD,
            uint256 totalFrozenWCYDxAssets
        );
        function totalSupply() external view returns (uint256);
    }

The first uint256 is the aggregate frozen wCYD across authenticated remote Freezer reports; the second is the aggregate frozen wCYDx in source-converted CYD-equivalent units. Both are 18-decimal amounts and exclude local CurveYield custody. No chain ID argument or remote chain enumeration is required by MegaFreezer. The receiver never combines the two categories into a scalar.

The receiver owns source identity, authenticated peer mapping, source nonce/order, initialization and per-source snapshots. Maintain two independent running totals by replacing each source's prior snapshot: totalFrozenWCYD = totalFrozenWCYD - oldWCYD + newWCYD; totalFrozenWCYDxAssets = totalFrozenWCYDxAssets - oldWCYDxAssets + newWCYDxAssets. Never cumulatively add repeated full snapshots or compute a combined CYD-equivalent total in the receiver. A removed source's prior contributions must be removed exactly once; a replaced peer must not allow an old peer or stale nonce to overwrite the new report. Preserve the initialized-zero versus missing-report distinction of v2: the aggregate getter reverts if any configured source has no valid report. An empty configured set returns (0, 0). No admin/manual injection of balances. No newly imposed freshness threshold.

The receiver shall expose a constant-cost aggregate read, independent of the number of remote chains. A single configured source corresponds to one nonoverlapping custody report per source chain. Do not count the underlying backing of reported wrapped tokens again. The actual application receiver must use authenticated LayerZero delivery with the CurveYield DVN required as specified in v2.

## MegaFreezer integration

    uint256 mintedSupply = reporter.totalSupply();
    (uint256 remoteWCYD, uint256 remoteWCYDxAssets) = reporter.frozenBalances();
    uint256 globalWCYD = localWCYD + remoteWCYD;
    uint256 globalWCYDxAssets = localWCYDxAssets + remoteWCYDxAssets;
    uint256 totalFrozenCYD = localNativeCYD + globalWCYD + globalWCYDxAssets;

Here the local variables represent the existing nonoverlapping locally held amounts, with wCYDx converted locally using its authoritative conversion. MegaFreezer alone performs the final sum of the categories. Configure only one receiver address, not a list of chain IDs or messaging contracts. All chain additions/removals and remote reporting state are handled by the receiver. Preserve existing local custody, supply, price and freeze-adjusted valuation behavior. No raw remote share-count field may be presented as a global total based on this normalized two-value ABI.

The `totalSupply()` read returns the latest authenticated canonical issuance in 18-decimal units, reverting before initialization. It is not a sum of bridged token supplies or frozen balances. The receiver ABI is intentionally fixed before either contract's deployment. The source and receiver now share the same zero-argument two-word ABI, but the remote source reports only its local custody whereas the receiver reports the aggregates of all configured remote sources. The MegaFreezer agent must use the two-word receiver ABI rather than the superseded v3 scalar ABI. Return types do not change the function selector. Implemented in [FreezerReporterV2.sol](../contracts/src/FreezerReporterV2.sol), a surgical extension of V1. The original source and compiled V1 artifacts remain historical evidence. MegaFreezer V6 already consumes `totalSupply()` through its separate ICYDSupply interface; configure the same receiver as its supply source and frozen-balance reporter. No MegaFreezer, sidechain Freezer, native bridge or deployed Worker modifications are required for this ABI change. Production deployment, pathway configuration and DVN signing remain separate.

## Deployment sequence adjustment

Deploy/configure the shared CurveYield receiver; deploy and configure each remote Freezer as in v2; validate initial authenticated snapshots and independent replacement/removal of both aggregates; configure MegaFreezer with the one receiver address. Add further chains on the receiver without editing or reconfiguring MegaFreezer.
