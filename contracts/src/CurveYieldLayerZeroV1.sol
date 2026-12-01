// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {OApp, Origin, MessagingFee, MessagingReceipt} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OApp.sol";
import {OFT} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oft/OFT.sol";
import {OFTAdapter} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oft/OFTAdapter.sol";

interface ICurveYieldMessageReceiverV1 {
    function onCurveYieldMessage(uint32 sourceEid, address sourceSender, bytes32 guid, bytes calldata data) external payable;
}

/// @notice Authenticated application messages; the recipient must authenticate both this OApp
/// and the original source sender before performing privileged actions.
contract CurveYieldMessageV1 is OApp {
    event MessageReceived(bytes32 indexed guid, uint32 indexed sourceEid, address indexed sourceSender, address recipient, bytes data);
    constructor(address endpoint_, address owner_) OApp(endpoint_, owner_) Ownable(owner_) {}

    function quoteMessage(uint32 dstEid, address recipient, bytes calldata data, bytes calldata options)
        external view returns (MessagingFee memory)
    {
        return _quote(dstEid, abi.encode(msg.sender, recipient, data), options, false);
    }

    function sendMessage(uint32 dstEid, address recipient, bytes calldata data, bytes calldata options)
        external payable returns (MessagingReceipt memory)
    {
        require(recipient != address(0), "zero recipient");
        return _lzSend(dstEid, abi.encode(msg.sender, recipient, data), options, MessagingFee(msg.value, 0), msg.sender);
    }

    function _lzReceive(Origin calldata origin, bytes32 guid, bytes calldata message, address, bytes calldata)
        internal override
    {
        (address sender, address recipient, bytes memory data) = abi.decode(message, (address,address,bytes));
        ICurveYieldMessageReceiverV1(recipient).onCurveYieldMessage{value: msg.value}(origin.srcEid, sender, guid, data);
        emit MessageReceived(guid, origin.srcEid, sender, recipient, data);
    }
}

/// @notice One canonical, lossless ERC20 escrow per mesh. Do not use fee-on-transfer or rebasing assets.
contract CurveYieldOFTAdapterV1 is OFTAdapter {
    constructor(address token_, address endpoint_, address owner_) OFTAdapter(token_, endpoint_, owner_) Ownable(owner_) {}
    // The pinned upstream casts to uint64. Reject truncation instead of locking excess tokens.
    function _toSD(uint256 amount) internal view override returns (uint64) {
        require(amount / decimalConversionRate <= type(uint64).max, "shared amount overflow");
        return super._toSD(amount);
    }
}

/// @notice Zero-initial-supply remote representation; only authenticated OFT delivery mints.
contract CurveYieldOFTV1 is OFT {
    constructor(string memory name_, string memory symbol_, address endpoint_, address owner_)
        OFT(name_, symbol_, endpoint_, owner_) Ownable(owner_) {}
    function _toSD(uint256 amount) internal view override returns (uint64) {
        require(amount / decimalConversionRate <= type(uint64).max, "shared amount overflow");
        return super._toSD(amount);
    }
}
