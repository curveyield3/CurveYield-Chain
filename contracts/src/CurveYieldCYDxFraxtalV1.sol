// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {OApp,Origin,MessagingFee,MessagingReceipt} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oapp/OApp.sol";
import {ILayerZeroEndpointV2,MessagingParams} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {CurveYieldXTokenExternal} from "./CurveYieldXTokenExternal.sol";
import {SidechainFreezerV4} from "./SidechainFreezerV4.sol";
import {FraxtalBridgeFees} from "./FraxtalBridgeFeesV1.sol";

/// @notice Exact-share bridge for the existing taxed CYDx representation.
/// @dev Arbitrum escrows; Fraxtal's unchanged external token mints/burns exclusively through this gateway.
/// Native OApp authentication and endpoint replay protection are inherited. Full uint256 share units,
/// not OFT's six-decimal wire denomination, avoid stranding a burn accumulator's fractional shares.
contract CurveYieldCYDxFraxtalGatewayV1 is OApp,FraxtalBridgeFees {
    using SafeERC20 for IERC20;
    CurveYieldXTokenExternal public immutable token;
    uint32 public immutable remoteEid;
    address public immutable arbitrumBurner;
    bool public immutable escrow;
    event SharesSent(bytes32 indexed guid,address indexed sender,address indexed recipient,uint256 gross,uint256 shares);
    event SharesReceived(bytes32 indexed guid,address indexed recipient,uint256 shares,uint256 received);
    error Slippage();
    error WrongChain();

    constructor(address endpoint_,address owner_,address arbitrumCYDx,address burner_,uint64 delay,uint64 duration)
        OApp(endpoint_,owner_) Ownable(owner_) {
        if (block.chainid == 42161) {
            escrow=true;
            remoteEid=30255;
            token=CurveYieldXTokenExternal(arbitrumCYDx);
        } else if (block.chainid == 252) {
            remoteEid=30110;
            token=new CurveYieldXTokenExternal(address(this),arbitrumCYDx,owner_,delay,duration);
        } else revert WrongChain();
        arbitrumBurner=burner_;
        if(escrow)feeExempt[burner_]=true;
    }

    /// @notice Native messaging quote only. Destination tax/minimum is enforced on actual delivery.
    function quoteShares(address recipient,uint256 amount,uint256 minReceived,bytes calldata options)
        external view returns(MessagingFee memory) {
        return _quote(remoteEid,abi.encode(recipient,amount,minReceived),options,false);
    }

    /// @notice On Arbitrum approve this gateway to spend CYDx. On Fraxtal the immutable gateway burns caller shares.
    /// @param minReceived Minimum actual remote receipt; a changed destination tax can delay delivery until an exemption is active.
    function sendShares(address recipient,uint256 amount,uint256 minReceived,bytes calldata options,address refundTo)
        external payable returns(MessagingReceipt memory r) {
        require(recipient!=address(0)&&amount!=0,"invalid transfer");
        uint256 shares=amount;
        if(escrow) {
            uint256 before_=token.balanceOf(address(this));
            IERC20(address(token)).safeTransferFrom(msg.sender,address(this),amount);
            shares=token.balanceOf(address(this))-before_;
        } else token.bridgeBurn(msg.sender,amount);
        (,uint256 fee)=bridgeFees(msg.sender,amount);
        if(fee>=shares) revert Slippage();
        if(fee!=0){
            if(feeFreezer==address(0)||feeBurner==address(0))revert InvalidBridgeFee();
            uint256 half=fee/2;
            if(escrow){
                // Preserve exact nominal bridge-fee receipts even if the existing token's
                // separate transfer taxes are enabled. Only actual escrow expenditure is deducted.
                uint256 before_=token.balanceOf(address(this));
                _payEscrowFee(feeFreezer,fee-half);
                if(half!=0)_payEscrowFee(feeBurner,half);
                uint256 spent=before_-token.balanceOf(address(this));
                if(spent>=shares)revert Slippage();
                shares-=spent;
            }else{
                token.bridgeMint(feeFreezer,fee-half);
                if(half!=0)token.bridgeMint(feeBurner,half);
                shares-=fee;
            }
        }
        if(shares==0||shares<minReceived) revert Slippage();
        r=_lzSend(remoteEid,abi.encode(recipient,shares,minReceived),options,MessagingFee(msg.value,0),refundTo);
        emit SharesSent(r.guid,msg.sender,recipient,amount,shares);
    }

    function _payEscrowFee(address recipient,uint256 net) private {
        // The immutable external token credits taxes to its own configured recipients.
        // A tax paid to this recipient itself does not reduce its balance receipt.
        uint256 gross=net;
        if(!token.hasActiveExemption(address(this),recipient)){
            uint256 r1=token.taxRecipient1()==recipient?0:token.transferTaxRate1();
            uint256 r2=token.taxRecipient2()==recipient?0:token.transferTaxRate2();
            if(r1+r2!=0){
                gross=Math.mulDiv(net,100_000,100_000-r1-r2,Math.Rounding.Ceil);
                // Existing taxes round down separately, so remove any over-rounding.
                while(gross-Math.mulDiv(gross,r1,100_000)-Math.mulDiv(gross,r2,100_000)>net)--gross;
            }
        }
        IERC20(address(token)).safeTransfer(recipient,gross);
    }

    function _quote(uint32 eid,bytes memory message,bytes memory options,bool lzToken) internal view override returns(MessagingFee memory) {
        return _feeQuote(super._quote(eid,message,options,lzToken));
    }
    function _payNative(uint256 amount) internal override returns(uint256) {return _collectBridgeEth(amount);}

    /// @notice Existing address-pair exemption mechanism, specifically for the fixed Arbitrum Burner.
    /// No privileged bypass. Anyone may fund the request; an unexpired request cannot be overwritten.
    function prepareBurnExemption() external payable {
        if(!escrow) revert WrongChain();
        (,,,uint256 end)=token.requests(address(this));
        require(block.timestamp>=end,"request pending or active");
        token.requestExemption{value:msg.value}(address(this),arbitrumBurner);
    }

    function _lzReceive(Origin calldata,bytes32 guid,bytes calldata message,address,bytes calldata) internal override {
        (address recipient,uint256 shares,uint256 minimum)=abi.decode(message,(address,uint256,uint256));
        uint256 received=shares;
        if(escrow) {
            uint256 before_=token.balanceOf(recipient);
            IERC20(address(token)).safeTransfer(recipient,shares);
            received=token.balanceOf(recipient)-before_;
        } else token.bridgeMint(recipient,shares);
        if(received<minimum) revert Slippage();
        emit SharesReceived(guid,recipient,shares,received);
    }
}

/// @notice Same batched Burner pattern, with a fixed Arbitrum Burner destination and LayerZero transport.
contract FraxtalBurnerV1 {
    CurveYieldCYDxFraxtalGatewayV1 public immutable gateway;
    constructor(CurveYieldCYDxFraxtalGatewayV1 gateway_) { gateway=gateway_; }
    function quoteBurn(bytes calldata options) external view returns(MessagingFee memory) {
        uint256 amount=gateway.token().balanceOf(address(this));
        return gateway.quoteShares(gateway.arbitrumBurner(),amount,amount,options);
    }
    function bridgeBurn(bytes calldata options) external payable returns(MessagingReceipt memory) {
        uint256 amount=gateway.token().balanceOf(address(this));
        return gateway.sendShares{value:msg.value}(gateway.arbitrumBurner(),amount,amount,options,msg.sender);
    }
}

/// @notice FreezerReportSenderV6's native send pattern, updated to the existing V4 raw-share selector.
/// Destination and freezer are immutable; caller supplies only delivery options and the native fee.
contract FraxtalFreezerReportSenderV1 {
    ILayerZeroEndpointV2 public immutable endpoint;
    SidechainFreezerV4 public immutable freezer;
    bytes32 public immutable destination;
    constructor(address endpoint_,address delegate_,SidechainFreezerV4 freezer_,address arbitrumReporter) {
        endpoint=ILayerZeroEndpointV2(endpoint_);
        endpoint.setDelegate(delegate_);
        freezer=freezer_;
        destination=bytes32(uint256(uint160(arbitrumReporter)));
    }
    function _params(bytes calldata options) private view returns(MessagingParams memory) {
        (uint256 cyd,uint256 shares)=freezer.frozenShares();
        return MessagingParams(30110,destination,abi.encode(cyd,shares),options,false);
    }
    function quoteReport(bytes calldata options) external view returns(MessagingFee memory) {
        return endpoint.quote(_params(options),address(this));
    }
    function sendReport(bytes calldata options) external payable returns(MessagingReceipt memory) {
        return endpoint.send{value:msg.value}(_params(options),msg.sender);
    }
}
