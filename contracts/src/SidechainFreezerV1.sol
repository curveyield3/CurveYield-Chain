// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @notice Permanent side-chain custody of wCYD and wCYDx.
contract SidechainFreezerV1 {
    IERC20 private immutable wcyd;
    IERC20 private immutable wcydx;

    constructor(IERC20 wcyd_, IERC20 wcydx_) {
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

    /// @notice Raw token balances in wCYD, wCYDx order for the messaging sender.
    function Frozen() external view returns (uint256 frozenWCYD, uint256 frozenWCYDx) {
        return (FrozenCYD(), FrozenwCYDx());
    }
}
