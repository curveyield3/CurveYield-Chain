// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ILayerZeroEndpointV2, Origin} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {ILayerZeroReceiver} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroReceiver.sol";

interface IFreezerBalancesV7 {
    function frozenBalances() external view returns (uint256 frozenWCYD, uint256 frozenWCYDxAssets);
}

interface IFreezerReporter is IFreezerBalancesV7 {
    function totalSupply() external view returns (uint256);
}

/// @dev Exact IERC20Inbox.createRetryableTicket ABI at the pinned Nitro v3.2.0 revision.
interface ICurveYieldInbox {
    function createRetryableTicket(address to, uint256 l2CallValue, uint256 maxSubmissionCost,
        address excessFeeRefundAddress, address callValueRefundAddress, uint256 gasLimit,
        uint256 maxFeePerGas, uint256 tokenTotalFeeAmount, bytes calldata data) external returns (uint256);
}

/// @notice Aggregates authenticated non-Arbitrum Freezer reports and reads local custody on Arbitrum.
/// @dev CurveYield local custody is deliberately excluded.
/// @dev Configure exactly one trusted source peer per remote EID and require CurveYield DVN
/// in each receive-library ULN configuration. The official Arbitrum Endpoint authenticates delivery.
contract ArbitrumFreezerReporterV7 is ILayerZeroReceiver, IFreezerReporter {
    ILayerZeroEndpointV2 public immutable endpoint;
    address private immutable administrator;
    mapping(uint32 => bytes32) public peers;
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
    IFreezerBalancesV7 private immutable localFreezer;
    IERC20 private constant CYD = IERC20(0xcD01EE483a91177DFD70E4Feea4f9DFE150f3078);
    ICurveYieldInbox private constant INBOX = ICurveYieldInbox(0xdE4d823525352007E64B9388d4b88Bc1cFbbA8bc);
    address public childReceiver;
    uint256 public publicationNonce;

    error MissingReport();
    error InvalidReport();
    error StaleReport();
    error Unauthorized();

    event PeerSet(uint32 eid, bytes32 peer);

    event SnapshotAccepted(uint32 indexed eid, bytes32 indexed peer, uint64 nonce,
        uint256 frozenWCYD, uint256 frozenWCYDxAssets);

    event ChildReceiverConfigured(address indexed receiver);
    event SnapshotPublished(uint256 indexed nonce, uint256 indexed ticket, uint256 wcyd, uint256 wcydxAssets, uint256 supply);

    constructor(address endpoint_, address administrator_, IFreezerBalancesV7 localFreezer_) {
        require(block.chainid == 42161 && administrator_ != address(0));
        endpoint = ILayerZeroEndpointV2(endpoint_);
        administrator = administrator_;
        endpoint.setDelegate(administrator_);
        localFreezer = localFreezer_;
    }

    /// @notice Configure the destination after deploying its alias-authenticated receiver.
    function setChildReceiver(address receiver) external {
        if (msg.sender != administrator) revert Unauthorized();
        childReceiver = receiver;
        emit ChildReceiverConfigured(receiver);
    }

    /// @notice Retain native Endpoint configuration authority.
    function setDelegate(address delegate) external {
        if (msg.sender != administrator) revert Unauthorized();
        endpoint.setDelegate(delegate);
    }

    function allowInitializePath(Origin calldata origin) external view override returns (bool) {
        return origin.sender != bytes32(0) && peers[origin.srcEid] == origin.sender;
    }

    function nextNonce(uint32, bytes32) external pure override returns (uint64) {
        return 0;
    }

    /// @notice Set, replace or remove one remote source using native OApp peer configuration.
    /// @dev Retain the old peer's nonce high-water mark if that peer is subsequently re-added.
    function setPeer(uint32 eid, bytes32 peer) external {
        if (msg.sender != administrator) revert Unauthorized();
        bytes32 oldPeer = peers[eid];
        if (oldPeer == peer) return;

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
        peers[eid] = peer;
        emit PeerSet(eid, peer);
    }

    /// @notice The latest remote aggregates, separately, in 18-decimal CYD-equivalent units.
    /// @dev Zero is a valid initialized amount. Revert if any configured peer has not reported.
    function frozenBalances() public view override returns (uint256 totalFrozenWCYD, uint256 totalFrozenWCYDxAssets) {
        if (missingReports != 0) revert MissingReport();
        (uint256 localWCYD, uint256 localWCYDxAssets) = localFreezer.frozenBalances();
        return (totalWCYD + localWCYD, totalWCYDxAssets + localWCYDxAssets);
    }

    /// @notice Read the canonical token directly; no separate supply message is needed.
    function totalSupply() public view override returns (uint256) {
        return CYD.totalSupply();
    }

    /// @notice Publish one absolute aggregate using the actual CurveYield ERC20Inbox.
    /// @dev Caller approves CYD to this reporter. Fund the Inbox directly, then submit atomically.
    ///      Child call value and submission fee are zero; the child gas deposit is paid in CYD.
    function publish(uint256 gasLimit, uint256 maxFeePerGas) external returns (uint256 ticket) {
        address receiver = childReceiver;
        if (receiver == address(0)) revert MissingReport();
        (uint256 wcyd, uint256 wcydxAssets) = frozenBalances();
        uint256 supply = totalSupply();
        uint256 nonce = ++publicationNonce;
        uint256 fee = gasLimit * maxFeePerGas;
        require(CYD.transferFrom(msg.sender, address(INBOX), fee));
        ticket = INBOX.createRetryableTicket(receiver, 0, 0, msg.sender, msg.sender,
            gasLimit, maxFeePerGas, fee,
            abi.encodeCall(CurveYieldFreezerReporterV7.receiveSnapshot, (nonce, wcyd, wcydxAssets, supply)));
        emit SnapshotPublished(nonce, ticket, wcyd, wcydxAssets, supply);
    }

    function lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        external payable override
    {
        if (msg.sender != address(endpoint) || origin.sender == bytes32(0) || peers[origin.srcEid] != origin.sender)
            revert Unauthorized();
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

/// @notice CurveYield-native receiver. Only the aliased Arbitrum reporter can update it.
/// @dev A single absolute snapshot replaces all three amounts atomically.
contract CurveYieldFreezerReporterV7 is IFreezerReporter {
    address private immutable aliasedReporter;
    uint256 public lastNonce;
    uint256 private wcyd;
    uint256 private wcydxAssets;
    uint256 private supply;

    error Unauthorized();
    error MissingReport();

    event SnapshotAccepted(uint256 indexed nonce, uint256 wcyd, uint256 wcydxAssets, uint256 supply);

    constructor(address arbitrumReporter) {
        require(block.chainid == 7333 && arbitrumReporter != address(0));
        // Nitro AddressAliasHelper.applyL1ToL2Alias, arithmetic modulo 2**160.
        unchecked { aliasedReporter = address(uint160(arbitrumReporter) + uint160(0x1111000000000000000000000000000000001111)); }
    }

    function receiveSnapshot(uint256 nonce, uint256 wcyd_, uint256 wcydxAssets_, uint256 supply_) external {
        if (msg.sender != aliasedReporter) revert Unauthorized();
        // Out-of-order retryables are harmless and can be redeemed without overwriting newer data.
        if (nonce <= lastNonce) return;
        lastNonce = nonce;
        wcyd = wcyd_;
        wcydxAssets = wcydxAssets_;
        supply = supply_;
        emit SnapshotAccepted(nonce, wcyd_, wcydxAssets_, supply_);
    }

    function frozenBalances() external view override returns (uint256, uint256) {
        if (lastNonce == 0) revert MissingReport();
        return (wcyd, wcydxAssets);
    }

    function totalSupply() external view override returns (uint256) {
        if (lastNonce == 0) revert MissingReport();
        return supply;
    }
}
