// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

interface ICYD is IERC20 {
    function cap() external view returns (uint256);
}

interface IWCYDx is IERC20 {
    function convertToAssets(uint256 shares) external view returns (uint256);
}

/// @notice Required read interface for a local LayerZero reporting contract.
/// @dev Return the latest authenticated, nonoverlapping balances for chainId,
/// including the source-chain convertToAssets value at observation time.
/// All values use 18 decimals. Revert if no valid report exists.
interface IFreezerReporter {
    function frozenBalances(uint256 chainId) external view returns (
        uint256 cyd, uint256 wcyd, uint256 wcydx, uint256 wcydxAssets
    );
}

/// @notice Permanent token custody and freeze-adjusted CYD supply/valuation.
/// @dev No custody outflow, message handling, fee routing, or upgrade authority.
contract MegaFreezerV1 {
    ICYD public immutable cyd;
    IERC20 public immutable wcyd;
    IWCYDx public immutable wcydx;
    address public immutable administrator;

    address public oracle;
    bytes4 public oracleSelector;
    uint8 public oracleDecimals;

    struct Source {
        uint256 chainId;
        IFreezerReporter reporter;
    }
    Source[] public sources;

    struct Balances {
        uint256 cyd;
        uint256 wcyd;
        uint256 wcydx;
        uint256 wcydxAssets;
    }
    struct Stats {
        Balances balances;
        uint256 mintedSupply;
        uint256 maximumSupply;
        uint256 frozenSupply;
        uint256 effectiveSupply;
        uint256 effectiveMaximumSupply;
        uint256 priceUSD;
        uint256 marketCap;
        uint256 fdv;
        bool supplyAvailable;
        bool priceAvailable;
    }

    error Unauthorized();
    error InvalidSource();
    error InvalidConfiguration();
    event OracleConfigured(address indexed target, bytes4 selector, uint8 decimals);
    event MessagingContractConfigured(uint256 indexed chainId, address reporter);

    /// @dev On the canonical CYD chain, absent local wCYD/wCYDx may be zero.
    /// Only canonical or 1:1 backed 18-decimal representations may be configured.
    constructor(ICYD cyd_, IERC20 wcyd_, IWCYDx wcydx_, address administrator_) {
        if (address(cyd_) == address(0) || administrator_ == address(0)
            || address(cyd_) == address(wcyd_) || address(cyd_) == address(wcydx_)
            || (address(wcyd_) != address(0) && address(wcyd_) == address(wcydx_))) {
            revert InvalidConfiguration();
        }
        cyd = cyd_;
        wcyd = wcyd_;
        wcydx = wcydx_;
        administrator = administrator_;
    }

    modifier onlyAdministrator() {
        if (msg.sender != administrator) revert Unauthorized();
        _;
    }

    function setOracle(address target, bytes4 selector, uint8 decimals_) external onlyAdministrator {
        oracle = target;
        oracleSelector = selector;
        oracleDecimals = decimals_;
        emit OracleConfigured(target, selector, decimals_);
    }

    /// @notice Add, replace or remove (zero reporter) one remote chain's source.
    function setMessagingContract(uint256 chainId, IFreezerReporter reporter) external onlyAdministrator {
        if (chainId == 0 || chainId == block.chainid) revert InvalidSource();
        uint256 n = sources.length;
        for (uint256 i; i < n; ++i) {
            if (sources[i].chainId != chainId) continue;
            if (address(reporter) == address(0)) {
                sources[i] = sources[n - 1];
                sources.pop();
            } else {
                sources[i].reporter = reporter;
            }
            emit MessagingContractConfigured(chainId, address(reporter));
            return;
        }
        if (address(reporter) != address(0)) {
            sources.push(Source(chainId, reporter));
            emit MessagingContractConfigured(chainId, address(reporter));
        }
    }

    function localBalances() public view returns (Balances memory b) {
        b.cyd = cyd.balanceOf(address(this));
        if (address(wcyd) != address(0)) b.wcyd = wcyd.balanceOf(address(this));
        if (address(wcydx) != address(0)) {
            b.wcydx = wcydx.balanceOf(address(this));
            if (b.wcydx != 0) b.wcydxAssets = wcydx.convertToAssets(b.wcydx);
        }
    }

    /// @notice Read a configurable zero-argument scalar CYD/USD price.
    /// @dev Zero or malformed results are unavailable, not a market price.
    function readPrice() public view returns (uint256 price, bool available) {
        address target = oracle;
        bytes4 selector = oracleSelector;
        if (target == address(0)) return (0, false);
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
        s.balances = localBalances();
        uint256 n = sources.length;
        for (uint256 i; i < n; ++i) {
            Source storage source = sources[i];
            (uint256 c, uint256 w, uint256 x, uint256 a) =
                source.reporter.frozenBalances(source.chainId);
            s.balances.cyd += c;
            s.balances.wcyd += w;
            s.balances.wcydx += x;
            s.balances.wcydxAssets += a;
        }
        s.mintedSupply = cyd.totalSupply();
        s.maximumSupply = cyd.cap();
        s.frozenSupply = s.balances.cyd + s.balances.wcyd + s.balances.wcydxAssets;
        s.supplyAvailable = s.frozenSupply <= s.mintedSupply && s.mintedSupply <= s.maximumSupply;
        if (s.supplyAvailable) {
            s.effectiveSupply = s.mintedSupply - s.frozenSupply;
            s.effectiveMaximumSupply = s.maximumSupply - s.frozenSupply;
        }
        (s.priceUSD, s.priceAvailable) = readPrice();
        if (s.priceAvailable && s.priceUSD > type(uint256).max / (s.maximumSupply / 1e18)) {
            s.priceAvailable = false;
            s.priceUSD = 0;
        }
        if (s.supplyAvailable && s.priceAvailable) {
            s.marketCap = Math.mulDiv(s.effectiveSupply, s.priceUSD, 1e18);
            s.fdv = Math.mulDiv(s.effectiveMaximumSupply, s.priceUSD, 1e18);
        }
    }
}
