// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

interface ICYDxBridgeToken is IERC20 {
    function gateway() external view returns (address);
}

interface IOrbitBurnRouter {
    function getGateway(address token) external view returns (address);
    function outboundTransferCustomRefund(address token, address refundTo, address to, uint256 amount,
        uint256 maxGas, uint256 gasPriceBid, bytes calldata data) external payable returns (bytes memory);
}

/// @notice Arbitrum accumulator for CYDx shares designated for destruction on CurveYield.
contract Burner {
    using SafeERC20 for IERC20;
    IERC20 private constant CYD = IERC20(0xcD01EE483a91177DFD70E4Feea4f9DFE150f3078);
    address private constant INBOX = 0xdE4d823525352007E64B9388d4b88Bc1cFbbA8bc;
    IOrbitBurnRouter private constant ROUTER = IOrbitBurnRouter(address(uint160(0x006a523739d9d3e794690587c0e643d221b5aeefb0)));
    address public constant BURN_DESTINATION = 0x000000000000000000000000000000000000dEaD;
    ICYDxBridgeToken public immutable cydx;

    error NothingToBurn();
    error WrongGateway();
    event BurnBridged(uint256 indexed ticket, uint256 amount);

    constructor(ICYDxBridgeToken token) {
        cydx = token;
    }

    /// @notice Caller approves this contract to spend the exact CYD retryable fee.
    ///         The entire CYDx balance is bridged to the fixed burn destination.
    function bridgeBurn(uint256 gasLimit, uint256 maxFeePerGas) external returns (uint256 ticket) {
        uint256 amount = cydx.balanceOf(address(this));
        if (amount == 0) revert NothingToBurn();
        if (ROUTER.getGateway(address(cydx)) != cydx.gateway()) revert WrongGateway();
        uint256 fee = gasLimit * maxFeePerGas;
        CYD.safeTransferFrom(msg.sender, INBOX, fee);
        ticket = abi.decode(ROUTER.outboundTransferCustomRefund(address(cydx), msg.sender,
            BURN_DESTINATION, amount, gasLimit, maxFeePerGas, abi.encode(uint256(0), bytes(""), fee)), (uint256));
        emit BurnBridged(ticket, amount);
    }
}
