// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface ICYD is IERC20 {
    function cap() external view returns (uint256);
}

interface IWCYDx is IERC20 {
    function convertToAssets(uint256 shares) external view returns (uint256);
}

/// @dev Latest authenticated, nonoverlapping remote balances and source-chain
/// share conversion, all in 18-decimal units. Revert if no valid report exists.
interface IFreezerReporter {
    function frozenBalances(uint256 chainId) external view returns (
        uint256 cyd, uint256 wcyd, uint256 wcydx, uint256 wcydxAssets
    );
}

/// @notice Permanent custody and freeze-adjusted CYD supply/valuation.
contract MegaFreezerV3 {
    ICYD private immutable cyd;
    IERC20 private immutable wcyd;
    IWCYDx private immutable wcydx;
    address private immutable administrator;

    address private oracle;
    bytes4 private oracleSelector;
    uint256 private oracleScale;

    struct Source {
        uint256 chainId;
        IFreezerReporter reporter;
    }
    Source[] private sources;

    struct Stats {
        uint256 localCyd;
        uint256 localWcyd;
        uint256 localWcydx;
        uint256 localWcydxAssets;
        uint256 globalCyd;
        uint256 globalWcyd;
        uint256 globalWcydx;
        uint256 globalWcydxAssets;
        uint256 mintedSupply;
        uint256 maximumSupply;
        uint256 frozenSupply;
        uint256 effectiveSupply;
        uint256 effectiveMaximumSupply;
        uint256 priceUSD;
        uint256 marketCap;
        uint256 fdv;
    }

    error Unauthorized();
    event OracleConfigured(address indexed target, bytes4 selector, uint256 scale);
    event MessagingContractsConfigured();

    /// @dev On the canonical CYD chain, absent local wCYD/wCYDx may be zero.
    /// Assets must be distinct canonical or 1:1 backed 18-decimal representations.
    constructor(ICYD cyd_, IERC20 wcyd_, IWCYDx wcydx_, address administrator_) {
        require(address(cyd_) != address(0) && administrator_ != address(0));
        require(address(cyd_) != address(wcyd_) && address(cyd_) != address(wcydx_));
        require(address(wcyd_) == address(0) || address(wcyd_) != address(wcydx_));
        cyd = cyd_;
        wcyd = wcyd_;
        wcydx = wcydx_;
        administrator = administrator_;
    }

    modifier onlyAdministrator() {
        if (msg.sender != administrator) revert Unauthorized();
        _;
    }

    /// @param scale Raw oracle units per USD (e.g. 1e8 for an 8-decimal quote).
    /// @dev A zero target clears the oracle.
    function setOracle(address target, bytes4 selector, uint256 scale) external onlyAdministrator {
        require(target == address(0) || scale != 0);
        oracle = target;
        oracleSelector = selector;
        oracleScale = scale;
        emit OracleConfigured(target, selector, scale);
    }

    /// @notice Replace the complete source list. Ascending unique remote chain
    /// IDs prevent counting a chain twice; an empty list clears configuration.
    function setMessagingContracts(Source[] calldata list) external onlyAdministrator {
        delete sources;
        uint256 previous;
        for (uint256 i; i < list.length; ++i) {
            Source calldata source = list[i];
            require(source.chainId > previous && source.chainId != block.chainid);
            sources.push(source);
            previous = source.chainId;
        }
        emit MessagingContractsConfigured();
    }

    /// @notice All amounts and valuations use 18 decimals. A zero price means
    /// pricing is unavailable; marketCap and fdv are then also unavailable.
    /// Invalid supply totals or unavailable configured remote reports revert.
    function getStats() public view returns (Stats memory s) {
        s.localCyd = s.globalCyd = cyd.balanceOf(address(this));
        if (address(wcyd) != address(0)) s.localWcyd = s.globalWcyd = wcyd.balanceOf(address(this));
        if (address(wcydx) != address(0)) {
            s.localWcydx = s.globalWcydx = wcydx.balanceOf(address(this));
            if (s.localWcydx != 0) {
                s.localWcydxAssets = s.globalWcydxAssets = wcydx.convertToAssets(s.localWcydx);
            }
        }

        for (uint256 i; i < sources.length; ++i) {
            Source storage source = sources[i];
            (uint256 c, uint256 w, uint256 x, uint256 a) =
                source.reporter.frozenBalances(source.chainId);
            s.globalCyd += c;
            s.globalWcyd += w;
            s.globalWcydx += x;
            s.globalWcydxAssets += a;
        }

        s.mintedSupply = cyd.totalSupply();
        s.maximumSupply = cyd.cap();
        s.frozenSupply = s.globalCyd + s.globalWcyd + s.globalWcydxAssets;
        s.effectiveSupply = s.mintedSupply - s.frozenSupply;
        s.effectiveMaximumSupply = s.maximumSupply - s.frozenSupply;

        (bool ok, bytes memory data) = oracle.staticcall(abi.encodeWithSelector(oracleSelector));
        if (ok && data.length == 32 && oracleScale != 0) {
            uint256 raw = abi.decode(data, (uint256));
            if (raw <= type(uint256).max / 1e18) {
                uint256 price = raw * 1e18 / oracleScale;
                if (price <= type(uint256).max / s.maximumSupply) {
                    s.priceUSD = price;
                    s.marketCap = s.effectiveSupply * price / 1e18;
                    s.fdv = s.effectiveMaximumSupply * price / 1e18;
                }
            }
        }
    }

    /// @notice Total globally frozen CYD-equivalent, in 18-decimal token units.
    function FrozenCYD() external view returns (uint256) {
        return getStats().frozenSupply;
    }

    /// @notice Freeze-adjusted market capitalization in 18-decimal USD.
    function MarketCap() external view returns (uint256) {
        return getStats().marketCap;
    }

    /// @notice Freeze-adjusted FDV in 18-decimal USD.
    function FDV() external view returns (uint256) {
        return getStats().fdv;
    }
}
