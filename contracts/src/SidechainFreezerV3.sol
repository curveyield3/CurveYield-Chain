// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";

/// @notice Permanent side-chain custody of CYD and CYDx.
contract SidechainFreezerV3 {
    IERC20 private immutable cyd;
    IERC4626 private immutable cydx;

    constructor(IERC20 cyd_, IERC4626 cydx_) {
        cyd = cyd_;
        cydx = cydx_;
    }

    /// @notice Actual CYD balance held by this freezer.
    function FrozenCYD() public view returns (uint256) {
        return cyd.balanceOf(address(this));
    }

    /// @notice Actual CYDx token balance, not its CYD-equivalent value.
    function FrozenCYDx() public view returns (uint256) {
        return cydx.balanceOf(address(this));
    }

    /// @notice Frozen CYD and CYD-equivalent CYDx assets, in that order.
    function frozenBalances() external view returns (uint256 frozenCYD, uint256 frozenCYDxAssets) {
        return (FrozenCYD(), cydx.convertToAssets(FrozenCYDx()));
    }
}
