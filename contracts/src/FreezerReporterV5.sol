// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {OAppCore} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppCore.sol";
import {MessagingParams, MessagingFee, MessagingReceipt} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {OAppReceiver, Origin} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppReceiver.sol";

interface IFreezerBalancesV5 {
    function frozenBalances() external view returns (uint256 frozenWCYD, uint256 frozenWCYDxAssets);
}

interface IFreezerReporter is IFreezerBalancesV5 {
    function totalSupply() external view returns (uint256);
}

/// @notice Publishes the designated remote Freezer's actual two-value snapshot.
/// @dev The caller funds the native LayerZero messaging fee. No token custody.
contract FreezerReportSenderV5 is OAppCore {
    IFreezerBalancesV5 private immutable freezer;
    uint32 private immutable homeEid;
    IERC20 private constant CANONICAL_CYD = IERC20(address(bytes20(hex"cd01ee483a91177dfd70e4feea4f9dfe150f3078")));

    error NotCanonicalChain();
    error InvalidReport();

    constructor(address endpoint_, address administrator, IFreezerBalancesV5 freezer_, uint32 homeEid_)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {
        freezer = freezer_;
        homeEid = homeEid_;
    }

    // Native-only transport: reuse the verified Endpoint ABI without OAppSender's
    // token-fee machinery. Retain the OApp discovery and configuration interface.
    function oAppVersion() public pure override returns (uint64, uint64) {
        return (1, 0);
    }

    function _params(bool supply, bytes calldata options) private view returns (MessagingParams memory) {
        if (supply && block.chainid != 42161) revert NotCanonicalChain();
        (bool ok, bytes memory message) = (supply ? address(CANONICAL_CYD) : address(freezer))
            .staticcall(abi.encodeWithSelector(supply ? IERC20.totalSupply.selector : IFreezerBalancesV5.frozenBalances.selector));
        if (!ok) {
            assembly ("memory-safe") { revert(add(message, 32), mload(message)) }
        }
        // The verified counterpart ABI is exactly one or two uint256 words.
        // Reject malformed results rather than relaying caller-controlled data.
        if (message.length != (supply ? 32 : 64)) revert InvalidReport();
        return MessagingParams(homeEid, _getPeerOrRevert(homeEid), message, options, false);
    }

    /// @param supply True for canonical CYD issuance; false for frozen balances.
    function quoteReport(bool supply, bytes calldata options) external view returns (MessagingFee memory) {
        return endpoint.quote(_params(supply, options), address(this));
    }

    /// @param supply True for canonical CYD issuance; false for frozen balances.
    function sendReport(bool supply, bytes calldata options) external payable returns (MessagingReceipt memory) {
        return endpoint.send{value: msg.value}(_params(supply, options), msg.sender);
    }
}

/// @notice Maintains two independent aggregate balances from authenticated remote Freezers.
/// @dev Configure exactly one trusted source peer per remote EID and require CurveYield DVN
/// in each receive-library ULN configuration. The upstream Endpoint and OAppReceiver authenticate delivery.
contract FreezerReportReceiverV5 is OAppReceiver, IFreezerReporter {
    struct Snapshot {
        uint256 wcyd;
        uint256 wcydxAssets;
        uint64 nonce;
        bool initialized;
    }

    mapping(uint32 => mapping(bytes32 => Snapshot)) private snapshots;
    uint256 private totalWCYD;
    uint256 private totalWCYDxAssets;
    uint256 private missingReports;
    uint32 public immutable canonicalSupplyEid;
    uint256 private canonicalSupply;
    bool private supplyInitialized;
    mapping(bytes32 => uint64) private supplyNonces;

    error MissingReport();
    error InvalidReport();
    error StaleReport();
    error InvalidSupplySource();

    event SnapshotAccepted(uint32 indexed eid, bytes32 indexed peer, uint64 nonce,
        uint256 frozenWCYD, uint256 frozenWCYDxAssets);

    event SupplyAccepted(bytes32 indexed peer, uint64 nonce, uint256 supply);

    constructor(address endpoint_, address administrator, uint32 canonicalSupplyEid_)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {
        canonicalSupplyEid = canonicalSupplyEid_;
    }

    /// @notice Set, replace or remove one remote source using native OApp peer configuration.
    /// @dev Retain the old peer's nonce high-water mark if that peer is subsequently re-added.
    function setPeer(uint32 eid, bytes32 peer) public override onlyOwner {
        bytes32 oldPeer = peers[eid];
        if (oldPeer == peer) return;
        if (eid == canonicalSupplyEid) supplyInitialized = false;

        // Every initialized active snapshot is included in both totals.
        // missingReports counts uninitialized active EIDs (at most 2**32).
        unchecked {
            if (oldPeer != bytes32(0)) {
                Snapshot storage previous = snapshots[eid][oldPeer];
                if (previous.initialized) {
                    totalWCYD -= previous.wcyd;
                    totalWCYDxAssets -= previous.wcydxAssets;
                    previous.initialized = false;
                } else {
                    --missingReports;
                }
            }
            if (peer != bytes32(0)) ++missingReports;
        }
        _setPeer(eid, peer);
    }

    /// @notice The latest remote aggregates, separately, in 18-decimal CYD-equivalent units.
    /// @dev Zero is a valid initialized amount. Revert if any configured peer has not reported.
    function frozenBalances() external view override returns (uint256 totalFrozenWCYD, uint256 totalFrozenWCYDxAssets) {
        if (missingReports != 0) revert MissingReport();
        return (totalWCYD, totalWCYDxAssets);
    }

    /// @notice Latest authenticated canonical Arbitrum CYD issuance in 18-decimal units.
    function totalSupply() external view override returns (uint256) {
        if (!supplyInitialized) revert MissingReport();
        return canonicalSupply;
    }

    function _lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        internal override
    {
        if (message.length == 32) {
            if (origin.srcEid != canonicalSupplyEid) revert InvalidSupplySource();
            if (origin.nonce <= supplyNonces[origin.sender]) revert StaleReport();
            canonicalSupply = abi.decode(message, (uint256));
            supplyNonces[origin.sender] = origin.nonce;
            supplyInitialized = true;
            emit SupplyAccepted(origin.sender, origin.nonce, canonicalSupply);
            return;
        }
        if (message.length != 64) revert InvalidReport();
        Snapshot storage previous = snapshots[origin.srcEid][origin.sender];
        if (origin.nonce <= previous.nonce) revert StaleReport();

        (uint256 wcyd, uint256 wcydxAssets) = abi.decode(message, (uint256, uint256));
        // The prior contribution is already included, or this active peer
        // contributes exactly one missing report. Additions stay checked.
        unchecked {
            if (previous.initialized) {
                totalWCYD -= previous.wcyd;
                totalWCYDxAssets -= previous.wcydxAssets;
            } else {
                --missingReports;
            }
        }
        totalWCYD += wcyd;
        totalWCYDxAssets += wcydxAssets;
        snapshots[origin.srcEid][origin.sender] = Snapshot(wcyd, wcydxAssets, origin.nonce, true);

        emit SnapshotAccepted(origin.srcEid, origin.sender, origin.nonce, wcyd, wcydxAssets);
    }
}
