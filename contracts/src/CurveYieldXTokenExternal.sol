// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Bridge representation of CYDx shares. The canonical vault is on CurveYield.
/// @dev The gateway is solely responsible for authenticated, backed cross-chain issuance.
contract CurveYieldXTokenExternal is ERC20 {
    address public immutable gateway;
    // Counterpart token address; uses the Arbitrum IArbToken ABI name.
    address public immutable l1Address;

    error InvalidConfiguration();
    error OnlyGateway();

    constructor(address gateway_, address counterpart_) ERC20("CurveYield Vault", "CYDx") {
        if (gateway_ == address(0) || counterpart_ == address(0)) revert InvalidConfiguration();
        gateway = gateway_;
        l1Address = counterpart_;
    }

    modifier onlyGateway() {
        if (msg.sender != gateway) revert OnlyGateway();
        _;
    }

    function bridgeMint(address account, uint256 amount) external onlyGateway {
        _mint(account, amount);
    }

    function bridgeBurn(address account, uint256 amount) external onlyGateway {
        _burn(account, amount);
    }
}
