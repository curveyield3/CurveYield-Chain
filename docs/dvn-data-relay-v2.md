# CurveYield DVN — Freezer reporting ABI v2

Supersedes the generic application-level data feed in [v1](dvn-data-relay-v1.md) for the Freezer/MegaFreezer use case. The independent LayerZero deployment, sole required CurveYield DVN, one Worker/one signer, deployment order and existing native-bridge preservation remain unchanged. This is an interface specification; no new contracts are compiled or deployed by this document.

## Fixed two-value application interface

Owner requirement: remote Freezers report frozen wCYD first, frozen wCYDx second, together in a single read. Source contract does not yet exist; its address is a later deployment input and not an ABI-design dependency.

Recommended accounting semantics for the two values (explicitly distinguish raw shares and CYD-equivalent value): both amounts are denominated in 18-decimal CYD-equivalent units. The first is frozen wCYD at its 1:1 CYD backing. The second is frozen wCYDx converted using the source token's authoritative share-to-assets read at observation time, with underlying asset semantics checked against the actual wCYDx contract. This matches the prior requirement to use the wCYDx conversion value for freeze-adjusted supply. If the owner instead requires the second return value to be raw wCYDx shares, a separately verified conversion input is needed; do not silently treat raw shares as equivalent to CYD. Do not claim raw remote share totals can be recovered from the two-value normalized interface.

Source Freezer ABI (on each remote chain):

    function frozenBalances() external view returns (
        uint256 frozenWCYD,
        uint256 frozenWCYDxAssets
    );

Application payload: abi.encode(frozenWCYD, frozenWCYDxAssets), exactly 64 bytes in that order. Both zero is a valid initialized report. The remote source read uses actual held frozen balances and the actual source wCYDx conversion; no externally supplied substitute data.

CurveYield messaging receiver ABI (shared receiver, multiple remote chain reports):

    function frozenBalances(uint256 chainId) external view returns (
        uint256 frozenWCYD,
        uint256 frozenWCYDxAssets
    );

The chainId argument is the source EVM chain ID (e.g. 42161 for Arbitrum), not the LayerZero endpoint ID. The receiver maps authenticated source endpoint/peer to the source chain ID. Revert for a configured source with no authenticated report; zero is not a substitute for missing data. Transport metadata (authenticated nonce/source ordering) is separate from the two-value application payload. Reject stale/out-of-order overwrites using the authenticated per-peer nonce. Do not add extra fields to the two-value data read. The receiver must only persist values through the authenticated LayerZero receive path with the required CurveYield DVN; no administrative/manual balance override.

## MegaFreezer integration

Observed actual source: contracts/src/MegaFreezerV3.sol currently declares IFreezerReporter.frozenBalances(uint256) returning four uint256 values (cyd, wcyd, wcydx, wcydxAssets), and sums all four into getStats(). This is incompatible with the two-word ABI even though the selector is identical (return types are not included in the function selector). The MegaFreezer agent must make the minimal coordinated ABI/accounting change before deployment; preserve local custody, oracle, minted supply, cap, and freeze-adjusted valuation behavior. Remote CYD directly held is not a reported field. Remote wCYD and converted wCYDx are added once, excluding backing custody already represented by the wrapped assets. Do not add raw shares to CYD totals or report a partial raw share total as a global total. No change to existing MegaFreezer V3 source is made by this specification; its currently active development must be coordinated to avoid concurrent overwrites.

## Deployment sequence

1. Freeze the source and receiver ABI and units; source/sink addresses need not exist yet.
2. Prepare the independent transport, receiver and remote sender (or integrate publish into the new remote Freezer if this is the smallest compatible implementation). Use exact upstream ABI, pinned license/source and authorized GitHub compilation/qualification; no edits to the accepted native bridge.
3. Deploy/configure private transport and DVN, and receiver on CurveYield. Source peer may be configured after remote Freezer deployment. No signing or broadcasts without applicable authorization.
4. Deploy remote Freezer with the same source read ABI, wire source peer, assign CurveYield DVN, fund delivery and publish first snapshot.
5. Verify receiver readback equals actual authenticated source read and no-bypass/ordering properties within authorized scope. Configure MegaFreezer to read receiver address for chain 42161. Future chains reuse the ABI, not a new data format. Never count the same frozen backing twice.

No update cadence, stale threshold or fee model is newly imposed. Existing one-minute Worker discovery can remain; publishing policy can be set separately. If conversion accrues while raw share balances stay unchanged, a change-only publishing policy must compare the converted reported value as well as wCYD.
