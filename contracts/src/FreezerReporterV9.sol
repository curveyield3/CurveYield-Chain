// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ILayerZeroEndpointV2, Origin} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {ILayerZeroReceiver} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroReceiver.sol";

interface IFreezerSharesV9 {
    function frozenShares() external view returns (uint256 frozenCYD, uint256 frozenCYDxShares);
}

interface IFreezerReporterV9 is IFreezerSharesV9 {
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
contract ArbitrumFreezerReporterV9 is ILayerZeroReceiver, IFreezerReporterV9 {
    ILayerZeroEndpointV2 public immutable endpoint;
    address private immutable administrator;
    mapping(uint32 => bytes32) public peers;
    struct Snapshot {
        uint256 cyd;
        uint256 cydxShares;
        uint64 nonce;
        bool initialized;
    }

    mapping(uint32 => mapping(bytes32 => Snapshot)) private snapshots;
    uint256 private totalCYD;
    uint256 private totalCYDxShares;
    uint256 private missingReports;
    IFreezerSharesV9 private immutable localFreezer;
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
        uint256 frozenCYD, uint256 frozenCYDxShares);

    event ChildReceiverConfigured(address indexed receiver);
    event SnapshotPublished(uint256 indexed nonce, uint256 indexed ticket, uint256 cyd, uint256 cydxShares, uint256 supply);

    constructor(address endpoint_, address administrator_, IFreezerSharesV9 localFreezer_) {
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
                    totalCYD -= previous.cyd;
                    totalCYDxShares -= previous.cydxShares;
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

    /// @notice The latest remote aggregates, separately, in 18-decimal token units (CYDx is reported in shares).
    /// @dev Zero is a valid initialized amount. Revert if any configured peer has not reported.
    function frozenShares() public view override returns (uint256 totalFrozenCYD, uint256 totalFrozenCYDxShares) {
        if (missingReports != 0) revert MissingReport();
        (uint256 localCYD, uint256 localCYDxShares) = localFreezer.frozenShares();
        return (totalCYD + localCYD, totalCYDxShares + localCYDxShares);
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
        (uint256 cyd, uint256 cydxShares) = frozenShares();
        uint256 supply = totalSupply();
        uint256 nonce = ++publicationNonce;
        uint256 fee = gasLimit * maxFeePerGas;
        require(CYD.transferFrom(msg.sender, address(INBOX), fee));
        ticket = INBOX.createRetryableTicket(receiver, 0, 0, msg.sender, msg.sender,
            gasLimit, maxFeePerGas, fee,
            abi.encodeCall(CurveYieldFreezerReporterV9.receiveSnapshot, (nonce, cyd, cydxShares, supply)));
        emit SnapshotPublished(nonce, ticket, cyd, cydxShares, supply);
    }

    function lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        external payable override
    {
        if (msg.sender != address(endpoint) || origin.sender == bytes32(0) || peers[origin.srcEid] != origin.sender)
            revert Unauthorized();
        if (message.length != 64) revert InvalidReport();
        Snapshot storage previous = snapshots[origin.srcEid][origin.sender];
        if (origin.nonce <= previous.nonce) revert StaleReport();

        (uint256 cyd, uint256 cydxShares) = abi.decode(message, (uint256, uint256));
        // The prior contribution is already included, or this active peer
        // contributes exactly one missing report. Additions stay checked.
        unchecked {
            if (previous.initialized) {
                totalCYD -= previous.cyd;
                totalCYDxShares -= previous.cydxShares;
            } else {
                --missingReports;
            }
        }
        totalCYD += cyd;
        totalCYDxShares += cydxShares;
        snapshots[origin.srcEid][origin.sender] = Snapshot(cyd, cydxShares, origin.nonce, true);

        emit SnapshotAccepted(origin.srcEid, origin.sender, origin.nonce, cyd, cydxShares);
    }
}

/// @notice CurveYield-native receiver. Only the aliased Arbitrum reporter can update it.
/// @dev A single absolute snapshot replaces all three amounts atomically.
contract CurveYieldFreezerReporterV9 is IFreezerReporterV9 {
    address private immutable aliasedReporter;
    IERC4626 private immutable canonicalVault;
    uint256 public lastNonce;
    uint256 private cyd;
    uint256 private cydxShares;
    uint256 private supply;

    error Unauthorized();
    error MissingReport();

    event SnapshotAccepted(uint256 indexed nonce, uint256 cyd, uint256 cydxShares, uint256 supply);

    constructor(address arbitrumReporter, IERC4626 canonicalVault_) {
        require(block.chainid == 7333 && arbitrumReporter != address(0));
        canonicalVault = canonicalVault_;
        // Nitro AddressAliasHelper.applyL1ToL2Alias, arithmetic modulo 2**160.
        unchecked { aliasedReporter = address(uint160(arbitrumReporter) + uint160(0x1111000000000000000000000000000000001111)); }
    }

    function receiveSnapshot(uint256 nonce, uint256 cyd_, uint256 cydxShares_, uint256 supply_) external {
        if (msg.sender != aliasedReporter) revert Unauthorized();
        // Out-of-order retryables are harmless and can be redeemed without overwriting newer data.
        if (nonce <= lastNonce) return;
        lastNonce = nonce;
        cyd = cyd_;
        cydxShares = cydxShares_;
        supply = supply_;
        emit SnapshotAccepted(nonce, cyd_, cydxShares_, supply_);
    }

    function frozenShares() external view override returns (uint256 frozenCYD, uint256 frozenCYDxShares) {
        if (lastNonce == 0) revert MissingReport();
        return (cyd, cydxShares);
    }

    /// @notice Convert the authenticated remote share balance at the canonical vault's live PPS.
    function frozenBalances() external view returns (uint256 frozenCYD, uint256 frozenCYDxAssets) {
        if (lastNonce == 0) revert MissingReport();
        return (cyd, canonicalVault.convertToAssets(cydxShares));
    }

    function totalSupply() external view override returns (uint256) {
        if (lastNonce == 0) revert MissingReport();
        return supply;
    }
}
