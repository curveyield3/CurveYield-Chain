// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {OAppCore} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppCore.sol";
import {OAppSender, MessagingFee, MessagingReceipt} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppSender.sol";
import {OAppReceiver, Origin} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppReceiver.sol";

interface IFreezerBalancesV1 {
    function frozenBalances() external view returns (uint256 frozenWCYD, uint256 frozenWCYDxAssets);
}

/// @notice Publishes the designated remote Freezer's actual two-value snapshot.
/// @dev The caller funds the native LayerZero messaging fee. No token custody.
contract FreezerReportSenderV1 is OAppSender {
    IFreezerBalancesV1 public immutable freezer;
    uint32 public immutable homeEid;

    constructor(address endpoint_, address administrator, IFreezerBalancesV1 freezer_, uint32 homeEid_)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {
        freezer = freezer_;
        homeEid = homeEid_;
    }

    function _snapshot() private view returns (bytes memory) {
        (uint256 wcyd, uint256 wcydxAssets) = freezer.frozenBalances();
        return abi.encode(wcyd, wcydxAssets);
    }

    function quoteSnapshot(bytes calldata options) external view returns (MessagingFee memory) {
        return _quote(homeEid, _snapshot(), options, false);
    }

    function sendSnapshot(bytes calldata options) external payable returns (MessagingReceipt memory) {
        return _lzSend(homeEid, _snapshot(), options, MessagingFee(msg.value, 0), msg.sender);
    }
}

/// @notice Maintains two independent aggregate balances from authenticated remote Freezers.
/// @dev Configure exactly one trusted source peer per remote EID and require CurveYield DVN
/// in each receive-library ULN configuration. The upstream Endpoint and OAppReceiver authenticate delivery.
contract FreezerReportReceiverV1 is OAppReceiver, IFreezerBalancesV1 {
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

    error MissingReport();
    error InvalidReport();
    error StaleReport();

    event SnapshotAccepted(uint32 indexed eid, bytes32 indexed peer, uint64 nonce,
        uint256 frozenWCYD, uint256 frozenWCYDxAssets);

    constructor(address endpoint_, address administrator)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {}

    /// @notice Set, replace or remove one remote source using native OApp peer configuration.
    /// @dev Retain the old peer's nonce high-water mark if that peer is subsequently re-added.
    function setPeer(uint32 eid, bytes32 peer) public override onlyOwner {
        bytes32 oldPeer = peers[eid];
        if (oldPeer == peer) return;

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
        _setPeer(eid, peer);
    }

    /// @notice The latest remote aggregates, separately, in 18-decimal CYD-equivalent units.
    /// @dev Zero is a valid initialized amount. Revert if any configured peer has not reported.
    function frozenBalances() external view override returns (uint256 totalFrozenWCYD, uint256 totalFrozenWCYDxAssets) {
        if (missingReports != 0) revert MissingReport();
        return (totalWCYD, totalWCYDxAssets);
    }

    function _lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        internal override
    {
        if (message.length != 64) revert InvalidReport();
        Snapshot storage previous = snapshots[origin.srcEid][origin.sender];
        if (origin.nonce <= previous.nonce) revert StaleReport();

        (uint256 wcyd, uint256 wcydxAssets) = abi.decode(message, (uint256, uint256));
        if (previous.initialized) {
            totalWCYD -= previous.wcyd;
            totalWCYDxAssets -= previous.wcydxAssets;
        } else {
            --missingReports;
        }
        totalWCYD += wcyd;
        totalWCYDxAssets += wcydxAssets;
        snapshots[origin.srcEid][origin.sender] = Snapshot(wcyd, wcydxAssets, origin.nonce, true);

        emit SnapshotAccepted(origin.srcEid, origin.sender, origin.nonce, wcyd, wcydxAssets);
    }
}
