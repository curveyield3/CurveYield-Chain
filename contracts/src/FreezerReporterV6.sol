// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ILayerZeroEndpointV2, MessagingParams, MessagingReceipt, Origin} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {ILayerZeroReceiver} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroReceiver.sol";

interface IFreezerBalancesV6 {
    function frozenBalances() external view returns (uint256 frozenWCYD, uint256 frozenWCYDxAssets);
}

interface IFreezerReporter is IFreezerBalancesV6 {
    function totalSupply() external view returns (uint256);
}

/// @notice Publishes the designated remote Freezer's actual two-value snapshot.
/// @dev The caller funds the native LayerZero messaging fee. No token custody.
contract FreezerReportSenderV6 {
    ILayerZeroEndpointV2 private immutable endpoint;
    IFreezerBalancesV6 private immutable freezer;
    uint32 private immutable homeEid;
    bytes32 private immutable destination;
    IERC20 private constant CANONICAL_CYD = IERC20(address(bytes20(hex"cd01ee483a91177dfd70e4feea4f9dfe150f3078")));

    error NotCanonicalChain();
    error InvalidReport();

    constructor(address endpoint_, address administrator, IFreezerBalancesV6 freezer_, uint32 homeEid_, bytes32 destination_) {
        require(administrator != address(0) && destination_ != bytes32(0));
        endpoint = ILayerZeroEndpointV2(endpoint_);
        endpoint.setDelegate(administrator);
        freezer = freezer_;
        homeEid = homeEid_;
        destination = destination_;
    }

    /// @param supply True for canonical CYD issuance; false for frozen balances.
    /// @dev Quote through EndpointV2.quote(params, address(this)) off-chain.
    function sendReport(bool supply, bytes calldata options) external payable returns (MessagingReceipt memory) {
        if (supply && block.chainid != 42161) revert NotCanonicalChain();
        (bool ok, bytes memory message) = (supply ? address(CANONICAL_CYD) : address(freezer))
            .staticcall(abi.encodeWithSelector(supply ? IERC20.totalSupply.selector : IFreezerBalancesV6.frozenBalances.selector));
        if (!ok) {
            assembly ("memory-safe") { revert(add(message, 32), mload(message)) }
        }
        // The verified counterpart ABI is exactly one or two uint256 words.
        // Reject malformed results rather than relaying caller-controlled data.
        if (message.length != (supply ? 32 : 64)) revert InvalidReport();
        return endpoint.send{value: msg.value}(MessagingParams(homeEid, destination, message, options, false), msg.sender);
    }
}

/// @notice Maintains two independent aggregate balances from authenticated remote Freezers.
/// @dev Configure exactly one trusted source peer per remote EID and require CurveYield DVN
/// in each receive-library ULN configuration. The upstream Endpoint and OAppReceiver authenticate delivery.
contract FreezerReportReceiverV6 is ILayerZeroReceiver, IFreezerReporter {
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
    uint32 public immutable canonicalSupplyEid;
    uint256 private canonicalSupply;
    bool private supplyInitialized;
    mapping(bytes32 => uint64) private supplyNonces;

    error MissingReport();
    error InvalidReport();
    error StaleReport();
    error InvalidSupplySource();
    error Unauthorized();

    event PeerSet(uint32 eid, bytes32 peer);

    event SnapshotAccepted(uint32 indexed eid, bytes32 indexed peer, uint64 nonce,
        uint256 frozenWCYD, uint256 frozenWCYDxAssets);

    event SupplyAccepted(bytes32 indexed peer, uint64 nonce, uint256 supply);

    constructor(address endpoint_, address administrator_, uint32 canonicalSupplyEid_) {
        require(administrator_ != address(0));
        endpoint = ILayerZeroEndpointV2(endpoint_);
        administrator = administrator_;
        endpoint.setDelegate(administrator_);
        canonicalSupplyEid = canonicalSupplyEid_;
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
        peers[eid] = peer;
        emit PeerSet(eid, peer);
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

    function lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        external payable override
    {
        if (msg.sender != address(endpoint) || origin.sender == bytes32(0) || peers[origin.srcEid] != origin.sender)
            revert Unauthorized();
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
