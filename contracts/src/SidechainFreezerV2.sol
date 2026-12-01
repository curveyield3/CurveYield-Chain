// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";

/// @notice Permanent side-chain custody of wCYD and wCYDx.
contract SidechainFreezerV2 {
    IERC20 private immutable wcyd;
    IERC4626 private immutable wcydx;

    constructor(IERC20 wcyd_, IERC4626 wcydx_) {
        wcyd = wcyd_;
        wcydx = wcydx_;
    }

    /// @notice Actual wCYD balance held by this freezer.
    function FrozenCYD() public view returns (uint256) {
        return wcyd.balanceOf(address(this));
    }

    /// @notice Actual wCYDx token balance, not its CYD-equivalent value.
    function FrozenwCYDx() public view returns (uint256) {
        return wcydx.balanceOf(address(this));
    }

    /// @notice Frozen wCYD and CYD-equivalent wCYDx assets, in that order.
    function frozenBalances() external view returns (uint256 frozenWCYD, uint256 frozenWCYDxAssets) {
        return (FrozenCYD(), wcydx.convertToAssets(FrozenwCYDx()));
    }
}
