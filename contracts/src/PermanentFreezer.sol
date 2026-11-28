// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {OAppCore} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppCore.sol";
import {OAppSender, MessagingFee, MessagingReceipt} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppSender.sol";
import {OAppReceiver, Origin} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OAppReceiver.sol";
import {CurveYield} from "./CurveYield.sol";

/// @notice Permanent custody for one canonical CYD representation and its optional local vault.
/// @dev No asset-moving or approval function. Only enable native accounting on a CYD-gas chain.
contract FreezerCustody {
    IERC20Metadata public immutable cyd;
    IERC4626 public immutable vault;
    bool public immutable countNativeCYD;
    uint256 private immutable assetScale;

    error InvalidAsset();

    constructor(IERC20Metadata asset_, IERC4626 vault_, bool nativeCYD_) {
        uint8 decimals_ = asset_.decimals();
        if (decimals_ > 18 || (address(vault_) != address(0) &&
            (vault_.asset() != address(asset_) || address(vault_) == address(asset_)))) revert InvalidAsset();
        cyd = asset_;
        vault = vault_;
        countNativeCYD = nativeCYD_;
        assetScale = 10 ** (18 - decimals_);
    }

    receive() external payable {}

    /// @notice All asset amounts normalized to 18-decimal CYD, shares in their native units.
    function localBalances() public view returns (uint256 direct, uint256 shares, uint256 vaultBacking) {
        direct = cyd.balanceOf(address(this)) * assetScale;
        if (countNativeCYD) direct += address(this).balance;
        if (address(vault) != address(0)) {
            shares = vault.balanceOf(address(this));
            vaultBacking = vault.convertToAssets(shares) * assetScale;
        }
    }
}

/// @notice Caller-funded, absolute snapshots via the upstream LayerZero OApp sender.
/// @dev The reported local vault must itself hold a verified one-to-one CYD representation.
contract PermanentFreezer is FreezerCustody, OAppSender {
    uint32 public immutable homeEid;

    constructor(IERC20Metadata asset_, IERC4626 vault_, bool nativeCYD_,
        address endpoint_, uint32 homeEid_, address administrator)
        FreezerCustody(asset_, vault_, nativeCYD_)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {
        homeEid = homeEid_;
    }

    function _report(uint256 incomingFee) private view returns (bytes memory) {
        (uint256 direct, uint256 shares, uint256 backing) = localBalances();
        // msg.value is already part of the contract balance but is not frozen.
        if (countNativeCYD) direct -= incomingFee;
        return abi.encode(direct, shares, backing, block.number, block.timestamp);
    }

    function quoteSnapshot(bytes calldata options) external view returns (MessagingFee memory) {
        return _quote(homeEid, _report(0), options, false);
    }

    function sendSnapshot(bytes calldata options) external payable returns (MessagingReceipt memory) {
        return _lzSend(homeEid, _report(msg.value), options, MessagingFee(msg.value, 0), msg.sender);
    }
}

/// @notice Aggregates authenticated frozen balances and reads a configurable scalar CYD/USD oracle.
/// @dev Remote totals are snapshots, not synchronous reads. Administrator controls reporting only.
contract MegaFreezer is FreezerCustody, OAppReceiver {
    struct Snapshot {
        uint256 direct;
        uint256 shares;
        uint256 backing;
        uint256 sourceBlock;
        uint256 sourceTime;
        uint64 nonce;
    }

    struct Stats {
        uint256 maximumSupply;
        uint256 issuedSupply;
        uint256 knownFrozen;
        uint256 effectiveSupply;
        uint256 effectiveMaximumSupply;
        uint256 priceUSD;
        uint256 effectiveMarketValueUSD;
        uint256 fdvUSD;
        uint256 freezeAdjustedFdvUSD;
        uint256 oldestObservation;
        uint256 sourcesReported;
        uint256 sourcesExpected;
        bool supplyAvailable;
        bool priceAvailable;
    }

    uint32[] public sourceEids;
    mapping(uint32 => bool) private registered;
    mapping(uint32 => mapping(bytes32 => Snapshot)) public snapshots;
    address public oracleAddress;
    bytes4 public oracleSelector;
    uint8 public oracleDecimals;

    event OracleConfigured(address indexed target, bytes4 selector, uint8 decimals);
    event SnapshotAccepted(uint32 indexed eid, bytes32 indexed peer, uint64 nonce,
        uint256 direct, uint256 shares, uint256 backing, uint256 sourceBlock, uint256 sourceTime);
    error StaleSnapshot();

    constructor(CurveYield canonicalCYD, IERC4626 vault_, address endpoint_, address administrator)
        FreezerCustody(canonicalCYD, vault_, false)
        OAppCore(endpoint_, administrator)
        Ownable(administrator)
    {}

    function setPeer(uint32 eid, bytes32 peer) public override onlyOwner {
        if (!registered[eid] && peer != bytes32(0)) {
            registered[eid] = true;
            sourceEids.push(eid);
        }
        _setPeer(eid, peer);
    }

    function sourceCount() external view returns (uint256) { return sourceEids.length; }

    function _lzReceive(Origin calldata origin, bytes32, bytes calldata message, address, bytes calldata)
        internal override
    {
        Snapshot storage previous = snapshots[origin.srcEid][origin.sender];
        if (origin.nonce <= previous.nonce) revert StaleSnapshot();
        (uint256 direct, uint256 shares, uint256 backing, uint256 sourceBlock, uint256 sourceTime) =
            abi.decode(message, (uint256, uint256, uint256, uint256, uint256));
        snapshots[origin.srcEid][origin.sender] = Snapshot(direct, shares, backing, sourceBlock, sourceTime, origin.nonce);
        emit SnapshotAccepted(origin.srcEid, origin.sender, origin.nonce, direct, shares, backing, sourceBlock, sourceTime);
    }

    function setOracle(address target, bytes4 selector, uint8 decimals_) external onlyOwner {
        oracleAddress = target;
        oracleSelector = selector;
        oracleDecimals = decimals_;
        emit OracleConfigured(target, selector, decimals_);
    }

    /// @notice Unavailable for failed or malformed reads; no observation timestamp is fabricated.
    function readPrice() public view returns (uint256 price, bool available) {
        address target = oracleAddress;
        bytes4 selector = oracleSelector;
        bool ok;
        uint256 raw;
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            mstore(ptr, selector)
            ok := staticcall(div(gas(), 2), target, ptr, 4, ptr, 32)
            ok := and(ok, eq(returndatasize(), 32))
            raw := mload(ptr)
        }
        if (!ok || raw == 0 || raw > uint256(type(int256).max)) return (0, false);
        uint8 d = oracleDecimals;
        if (d <= 18) {
            (ok, price) = Math.tryMul(raw, 10 ** (18 - d));
            if (!ok) return (0, false);
        } else {
            if (d > 95) return (0, false);
            price = raw / (10 ** (d - 18));
        }
        return (price, price != 0);
    }

    function getStats() external view returns (Stats memory s) {
        s.maximumSupply = CurveYield(address(cyd)).cap();
        s.issuedSupply = cyd.totalSupply();
        (uint256 direct,, uint256 backing) = localBalances();
        s.oldestObservation = block.timestamp;
        s.sourcesExpected = sourceEids.length;
        bool valid;
        (valid, s.knownFrozen) = Math.tryAdd(direct, backing);
        for (uint256 i; i < s.sourcesExpected; ++i) {
            uint32 eid = sourceEids[i];
            bytes32 peer = peers[eid];
            Snapshot storage r = snapshots[eid][peer];
            if (peer == bytes32(0) || r.nonce == 0) continue;
            ++s.sourcesReported;
            if (r.sourceTime < s.oldestObservation) s.oldestObservation = r.sourceTime;
            (bool ok, uint256 subtotal) = Math.tryAdd(r.direct, r.backing);
            if (!ok) { valid = false; continue; }
            (ok, subtotal) = Math.tryAdd(s.knownFrozen, subtotal);
            if (!ok) { valid = false; continue; }
            s.knownFrozen = subtotal;
        }
        s.supplyAvailable = valid && s.sourcesReported == s.sourcesExpected &&
            s.knownFrozen <= s.issuedSupply && s.issuedSupply <= s.maximumSupply;
        if (s.supplyAvailable) {
            s.effectiveSupply = s.issuedSupply - s.knownFrozen;
            s.effectiveMaximumSupply = s.maximumSupply - s.knownFrozen;
        }
        (s.priceUSD, s.priceAvailable) = readPrice();
        if (s.priceAvailable) {
            // The canonical cap is an integral number of 18-decimal CYD.
            if (s.priceUSD > type(uint256).max / (s.maximumSupply / 1e18)) {
                s.priceAvailable = false;
                s.priceUSD = 0;
            } else {
                s.fdvUSD = Math.mulDiv(s.maximumSupply, s.priceUSD, 1e18);
                if (s.supplyAvailable) {
                    s.effectiveMarketValueUSD = Math.mulDiv(s.effectiveSupply, s.priceUSD, 1e18);
                    s.freezeAdjustedFdvUSD = Math.mulDiv(s.effectiveMaximumSupply, s.priceUSD, 1e18);
                }
            }
        }
    }
}


// Native CYD fee transit account, not a freezer or a reporting source.
// It may only send native CYD through Nitro's canonical outbox to the parent freezer.
interface IArbSysWithdrawal {
    function withdrawEth(address destination) external payable returns (uint256);
}

contract NativeFeeFreezerSettlement {
    address public immutable parentFreezer;
    error NothingToSettle();

    constructor(address parentFreezer_) {
        if (parentFreezer_ == address(0)) revert FreezerCustody.InvalidAsset();
        parentFreezer = parentFreezer_;
    }

    receive() external payable {}

    function settle() external returns (uint256 messageId) {
        uint256 amount = address(this).balance;
        if (amount == 0) revert NothingToSettle();
        return IArbSysWithdrawal(address(100)).withdrawEth{value: amount}(parentFreezer);
    }
}


/// @dev Exact withdrawEth ABI from Nitro's pinned ArbSys interface.
interface INativeFeeArbSys {
    function withdrawEth(address destination) external payable returns (uint256);
}

/// @notice Child native fee receiver. Its entire balance can only be sent to
/// the immutable parent MegaFreezer through the canonical Nitro withdrawal.
/// @dev Pending withdrawals are not frozen balances; account on parent receipt.
contract NativeFeeFreezerSettlement {
    address public immutable parentFreezer;

    constructor(address parentFreezer_) {
        if (parentFreezer_ == address(0)) revert();
        parentFreezer = parentFreezer_;
    }

    receive() external payable {}

    function settle() external returns (uint256) {
        uint256 amount = address(this).balance;
        if (amount == 0) revert();
        return INativeFeeArbSys(address(100)).withdrawEth{value: amount}(parentFreezer);
    }
}
