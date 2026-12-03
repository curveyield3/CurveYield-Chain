// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {MessagingFee} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OApp.sol";
import {CurveYieldOFTAdapterV1,CurveYieldOFTV1} from "./CurveYieldLayerZeroV1.sol";

/// @notice Source-side bridge surcharges, independent of native LayerZero messaging fees.
abstract contract FraxtalBridgeFees is Ownable {
    using SafeERC20 for IERC20;
    address public constant FEE_SAFE = 0x47623C62f281807D615eeb4A2CEee9d97F9D3C49;
    // Official Fraxtal L2 Standard Bridge representation of Ethereum WETH (remoteToken = 0xC02a...).
    IERC20 public constant FRAXTAL_WETH = IERC20(address(uint160(0x00a8a59d73388d0c4344a7b0ba287ddb654227c38a)));
    uint256 public bridgeEthFee;
    uint256 public bridgeFlatTokenFee;
    uint16 public bridgeFeeBps;
    address public feeFreezer;
    address public feeBurner;
    mapping(address => bool) public feeExempt;

    event BridgeFeesConfigured(uint256 ethFee,uint256 flatTokenFee,uint16 bps);
    event BridgeFeeRecipientsConfigured(address freezer,address burner);
    event BridgeFeeExemptionSet(address indexed account,bool exempt);
    error InvalidBridgeFee();
    error BridgeNativeFeeFailed();

    constructor() { feeExempt[FEE_SAFE]=true; }

    function setBridgeFees(uint256 ethFee,uint256 flatTokenFee,uint16 bps) external onlyOwner {
        if(bps>10_000) revert InvalidBridgeFee();
        bridgeEthFee=ethFee;
        bridgeFlatTokenFee=flatTokenFee;
        bridgeFeeBps=bps;
        emit BridgeFeesConfigured(ethFee,flatTokenFee,bps);
    }

    function setBridgeFeeRecipients(address freezer,address burner) external onlyOwner {
        if(freezer==address(0)||burner==address(0)) revert InvalidBridgeFee();
        feeFreezer=freezer;
        feeBurner=burner;
        feeExempt[burner]=true;
        emit BridgeFeeRecipientsConfigured(freezer,burner);
        emit BridgeFeeExemptionSet(burner,true);
    }

    function setBridgeFeeExempt(address account,bool exempt) external onlyOwner {
        feeExempt[account]=exempt;
        emit BridgeFeeExemptionSet(account,exempt);
    }

    /// @notice ETH charge is payable as native ETH on Arbitrum, or ERC20 WETH on Fraxtal.
    /// CYDx flat token fee is in share units, calibrated from the canonical vault's convertToShares.
    function bridgeFees(address sender,uint256 gross) public view returns(uint256 ethFee,uint256 tokenFee) {
        if(!feeExempt[sender]){
            ethFee=bridgeEthFee;
            tokenFee=bridgeFlatTokenFee+Math.mulDiv(gross,bridgeFeeBps,10_000);
        }
    }

    function _feeQuote(MessagingFee memory fee) internal view returns(MessagingFee memory) {
        if(block.chainid==42161&&!feeExempt[msg.sender])fee.nativeFee+=bridgeEthFee;
        return fee;
    }

    /// @dev Called by the actual inherited OApp send path; no alternate untaxed send selector.
    function _collectBridgeEth(uint256 quotedNative) internal returns(uint256) {
        if(msg.value!=quotedNative) revert InvalidBridgeFee();
        uint256 charge=feeExempt[msg.sender]?0:bridgeEthFee;
        if(charge==0)return quotedNative;
        if(block.chainid==42161){
            (bool ok,)=payable(FEE_SAFE).call{value:charge}("");
            if(!ok)revert BridgeNativeFeeFailed();
            return quotedNative-charge;
        }
        FRAXTAL_WETH.safeTransferFrom(msg.sender,FEE_SAFE,charge);
        return quotedNative;
    }
}

/// @notice Fraxtal-route-only CYD adapter; other LayerZero meshes retain the unmodified adapter.
contract FraxtalCYDAdapterV1 is CurveYieldOFTAdapterV1,FraxtalBridgeFees {
    using SafeERC20 for IERC20;
    constructor(address token_,address endpoint_,address owner_) CurveYieldOFTAdapterV1(token_,endpoint_,owner_) {}

    function _debitView(uint256 amount,uint256 minimum,uint32 dstEid) internal view override returns(uint256 sent,uint256 received) {
        (,uint256 fee)=bridgeFees(msg.sender,amount);
        if(fee!=0&&fee>=amount)revert InvalidBridgeFee();
        (,received)=super._debitView(amount-fee,minimum,dstEid);
        if(fee!=0&&received==0)revert InvalidBridgeFee();
        sent=received+fee;
    }
    function _debit(address from,uint256 amount,uint256 minimum,uint32 dstEid) internal override returns(uint256 sent,uint256 received) {
        (sent,received)=_debitView(amount,minimum,dstEid);
        innerToken.safeTransferFrom(from,address(this),received);
        if(sent!=received)innerToken.safeTransferFrom(from,feeFreezer,sent-received);
    }
    function _quote(uint32 eid,bytes memory message,bytes memory options,bool lzToken) internal view override returns(MessagingFee memory) {
        return _feeQuote(super._quote(eid,message,options,lzToken));
    }
    function _payNative(uint256 amount) internal override returns(uint256) {return _collectBridgeEth(amount);}
}

/// @notice Fraxtal CYD OFT; only the bridged principal is burned, the fee is frozen locally.
contract FraxtalCYDOFTV1 is CurveYieldOFTV1,FraxtalBridgeFees {
    constructor(string memory name_,string memory symbol_,address endpoint_,address owner_) CurveYieldOFTV1(name_,symbol_,endpoint_,owner_) {}

    function _debitView(uint256 amount,uint256 minimum,uint32 dstEid) internal view override returns(uint256 sent,uint256 received) {
        (,uint256 fee)=bridgeFees(msg.sender,amount);
        if(fee!=0&&fee>=amount)revert InvalidBridgeFee();
        (,received)=super._debitView(amount-fee,minimum,dstEid);
        if(fee!=0&&received==0)revert InvalidBridgeFee();
        sent=received+fee;
    }
    function _debit(address from,uint256 amount,uint256 minimum,uint32 dstEid) internal override returns(uint256 sent,uint256 received) {
        (sent,received)=_debitView(amount,minimum,dstEid);
        _burn(from,received);
        if(sent!=received)_transfer(from,feeFreezer,sent-received);
    }
    function _quote(uint32 eid,bytes memory message,bytes memory options,bool lzToken) internal view override returns(MessagingFee memory) {
        return _feeQuote(super._quote(eid,message,options,lzToken));
    }
    function _payNative(uint256 amount) internal override returns(uint256) {return _collectBridgeEth(amount);}
}
