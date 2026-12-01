// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @notice Permanent side-chain custody of CYD and CYDx.
contract SidechainFreezerV4 {
    IERC20 private immutable cyd;
    IERC20 private immutable cydx;

    constructor(IERC20 cyd_, IERC20 cydx_) {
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

    /// @notice Frozen CYD and canonical CYDx share units, in that order.
    function frozenShares() external view returns (uint256 frozenCYD, uint256 frozenCYDxShares) {
        return (FrozenCYD(), FrozenCYDx());
    }
}
