// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @dev Local read interface for authenticated canonical CYD supply from Arbitrum One.
interface ICYDSupply {
    function totalSupply() external view returns (uint256);
}

interface IWCYDx is IERC20 {
    function convertToAssets(uint256 shares) external view returns (uint256);
}

/// @dev Latest authenticated, nonoverlapping remote balances and source-chain
/// share conversion, all in 18-decimal units. Revert if no valid report exists.
interface IFreezerReporter {
    function frozenBalances() external view returns (
        uint256 totalFrozenWCYD,
        uint256 totalFrozenWCYDxAssets
    );
}

/// @notice Permanent custody and freeze-adjusted CYD supply/valuation.
contract MegaFreezerV6 {
    uint256 private constant MAX_SUPPLY = 1_000_000_000 ether;
    ICYDSupply private immutable supply;
    IERC20 private immutable wcyd;
    IWCYDx private immutable wcydx;
    address private immutable administrator;

    address private oracle;
    bytes4 private oracleSelector;
    uint256 private oracleScale;

    IFreezerReporter private reporter;

    struct Stats {
        uint256 localCyd;
        uint256 localWcyd;
        uint256 localWcydx;
        uint256 localWcydxAssets;
        uint256 globalCyd;
        uint256 globalWcyd;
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
    event MessagingContractConfigured(address indexed reporter);

    /// @dev CurveYield Chain uses native CYD; supply_ reads canonical issuance locally.
    /// Absent local wCYD/wCYDx may be zero; configured tokens must be distinct.
    constructor(ICYDSupply supply_, IERC20 wcyd_, IWCYDx wcydx_, address administrator_) {
        require(address(supply_) != address(0) && administrator_ != address(0));
        require(address(wcyd_) == address(0) || address(wcyd_) != address(wcydx_));
        supply = supply_;
        wcyd = wcyd_;
        wcydx = wcydx_;
        administrator = administrator_;
    }

    /// @notice Accept native CYD permanently, with no withdrawal path.
    receive() external payable {}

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

    /// @notice Configure the sole aggregate remote reporter; zero clears it.
    function setMessagingContract(IFreezerReporter reporter_) external onlyAdministrator {
        reporter = reporter_;
        emit MessagingContractConfigured(address(reporter_));
    }

    /// @notice All amounts and valuations use 18 decimals. A zero price means
    /// pricing is unavailable; marketCap and fdv are then also unavailable.
    /// Invalid supply totals or unavailable configured remote reports revert.
    function getStats() public view returns (Stats memory s) {
        s.localCyd = s.globalCyd = address(this).balance;
        if (address(wcyd) != address(0)) s.localWcyd = s.globalWcyd = wcyd.balanceOf(address(this));
        if (address(wcydx) != address(0)) {
            s.localWcydx = wcydx.balanceOf(address(this));
            if (s.localWcydx != 0) {
                s.localWcydxAssets = s.globalWcydxAssets = wcydx.convertToAssets(s.localWcydx);
            }
        }

        if (address(reporter) != address(0)) {
            (uint256 remoteWCYD, uint256 remoteWCYDxAssets) = reporter.frozenBalances();
            s.globalWcyd += remoteWCYD;
            s.globalWcydxAssets += remoteWCYDxAssets;
        }

        s.mintedSupply = supply.totalSupply();
        s.maximumSupply = MAX_SUPPLY;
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
