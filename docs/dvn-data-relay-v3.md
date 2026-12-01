# CurveYield DVN — aggregated Freezer reporting ABI v3

Supersedes the receiver read interface and MegaFreezer integration in [v2](dvn-data-relay-v2.md). All unchanged transport, source ABI, units, DVN requirements and native-bridge preservation remain as specified there. The owner's new requirement is to keep all remote-chain tracking out of MegaFreezer.

## Remote Freezer source ABI (unchanged)

    function frozenBalances() external view returns (
        uint256 frozenWCYD,
        uint256 frozenWCYDxAssets
    );

The remote source returns the frozen wCYD amount first, frozen wCYDx CYD-equivalent assets second, both in 18-decimal units. The wire payload remains abi.encode(frozenWCYD, frozenWCYDxAssets), 64 bytes. No remote Freezer source address is needed to fix this interface.

## CurveYield receiver: sole MegaFreezer-facing interface

    interface IFreezerReporter {
        function frozenBalances() external view returns (uint256);
    }

The single uint256 is the aggregate CYD-equivalent value of all authenticated remote Freezer reports, excluding local CurveYield custody. No chain ID argument or remote chain enumeration is required by MegaFreezer.

The receiver owns source identity, authenticated peer mapping, source nonce/order, initialization and per-source snapshots. Maintain an aggregate by replacing each source's prior contribution: aggregate = aggregate - oldContribution + newContribution, where newContribution = frozenWCYD + frozenWCYDxAssets. Never cumulatively add repeated full snapshots. A removed source's prior contribution must be removed exactly once; a replaced peer must not allow an old peer or stale nonce to overwrite the new report. Preserve the initialized-zero versus missing-report distinction of v2: the aggregate getter reverts if any configured source has no valid report. An empty configured set returns zero. No admin/manual injection of balances. No newly imposed freshness threshold.

The receiver shall expose a constant-cost aggregate read, independent of the number of remote chains. A single configured source corresponds to one nonoverlapping custody report per source chain. Do not count the underlying backing of reported wrapped tokens again. The actual application receiver must use authenticated LayerZero delivery with the CurveYield DVN required as specified in v2.

## MegaFreezer integration

    uint256 totalFrozenCYD = localFrozenCYD + reporter.frozenBalances();

Here localFrozenCYD is the existing locally held CYD-equivalent calculation. Configure only one receiver address, not a list of chain IDs or messaging contracts. All chain additions/removals and remote reporting state are handled by the receiver. Preserve existing local custody, supply, price and freeze-adjusted valuation behavior. No raw remote share-count field may be presented as a global total based on this scalar ABI.

The receiver ABI is intentionally fixed before either contract's deployment. The remote source function has the same zero-argument selector but a different return layout (two words versus one); the two roles are on different contracts and must not be interchanged. The MegaFreezer agent should use the one-word receiver ABI only. No existing Solidity or deployed Worker is modified by this interface specification. No compile, test, deployment or signing is claimed.

## Deployment sequence adjustment

Deploy/configure the shared CurveYield receiver; deploy and configure each remote Freezer as in v2; validate initial authenticated snapshots and aggregate replacement/removal; configure MegaFreezer with the one receiver address. Add further chains on the receiver without editing or reconfiguring MegaFreezer.
