// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ILayerZeroEndpointV2,Origin,MessagingFee,MessagingReceipt} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {SetConfigParam} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/IMessageLibManager.sol";
import {IOFT,SendParam} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oft/interfaces/IOFT.sol";
import {CurveYieldCYDxFraxtalGatewayV1,FraxtalBurnerV1,FraxtalFreezerReportSenderV1} from "../src/CurveYieldCYDxFraxtalV1.sol";
import {CurveYieldOFTV1,CurveYieldOFTAdapterV1} from "../src/CurveYieldLayerZeroV1.sol";
import {CurveYieldDVNV1,CurveYieldExecutorV1} from "../src/CurveYieldLayerZeroWorkersV1.sol";
import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";
import {SidechainFreezerV4} from "../src/SidechainFreezerV4.sol";
import {ArbitrumFreezerReporterV9} from "../src/FreezerReporterV9.sol";

interface VmFraxtalV1 {
    function createSelectFork(string calldata,uint256) external returns(uint256);
    function selectFork(uint256) external;
    function envString(string calldata) external view returns(string memory);
    function envUint(string calldata) external view returns(uint256);
    function deal(address,uint256) external;
    function prank(address) external;
    function expectRevert() external;
    function warp(uint256) external;
}
struct UlnFraxtalV1 {
    uint64 confirmations;uint8 requiredDVNCount;uint8 optionalDVNCount;uint8 optionalDVNThreshold;
    address[] requiredDVNs;address[] optionalDVNs;
}
interface IFraxtalULN {
    function verify(bytes calldata,bytes32,uint64) external;
    function commitVerification(bytes calldata,bytes32) external;
    function getUlnConfig(address,uint32) external view returns(UlnFraxtalV1 memory);
    function getAppUlnConfig(address,uint32) external view returns(UlnFraxtalV1 memory);
}
interface IFraxtalPeer {function setPeer(uint32,bytes32) external;}
contract FraxtalCYDxQualificationV1 {
    VmFraxtalV1 private constant vm=VmFraxtalV1(address(uint160(uint256(keccak256("hevm cheat code")))));
    ILayerZeroEndpointV2 private constant ep=ILayerZeroEndpointV2(0x1a44076050125825900e736c501f859c50fE728c);
    CurveYieldXTokenExternal private constant arbX=CurveYieldXTokenExternal(address(uint160(0x00f8cc3a8dbc3d100a79d2eff4492c7b809837ec0b)));
    IERC20 private constant arbCYD=IERC20(address(uint160(0x00cd01ee483a91177dfd70e4feea4f9dfe150f3078)));
    address private constant safe=address(uint160(0x0047623c62f281807d615eeb4a2ceee9d97f9d3c49));
    address private constant burner=address(uint160(0x001deb3b12b8e6dd2180bacb843ac5e78cc8f16763));
    address private constant reporterAdmin=address(uint160(0x009f2b20a772246960810045905b7daccf960ee288));
    ArbitrumFreezerReporterV9 private constant reporter=ArbitrumFreezerReporterV9(address(uint160(0x006375ac2fe22a5514d782c17008cbb72ee8b1e3a4)));
    address private constant verifier=address(0x1234);
    uint64 private constant CONF=20;
    struct Side {uint32 eid;uint32 remote;address send;address recv;address[] dvns;CurveYieldDVNV1 dvn;CurveYieldExecutorV1 executor;}
    function b32(address a) private pure returns(bytes32){return bytes32(uint256(uint160(a)));}
    function options() private pure returns(bytes memory){return abi.encodePacked(uint16(3),uint8(1),uint16(17),uint8(1),uint128(300000));}
    function _side(bool a) private returns(Side memory s){
        s.eid=a?30110:30255;s.remote=a?30255:30110;
        s.send=a?address(uint160(0x00975bcd720be66659e3eb3c0e4f1866a3020e493a)):address(uint160(0x00377530cda84dfb2673bf4d145dcf0c4d7fdcb5b6));
        s.recv=a?address(uint160(0x007b9e184e07a6ee1ac23eae0fe8d6be2f663f05e6)):address(uint160(0x008bc1e36f015b9902b54b1387a4d733cebc2f5a4e));
        s.dvn=new CurveYieldDVNV1(address(this),s.send,s.recv,s.remote,verifier,1);
        s.executor=new CurveYieldExecutorV1(address(this),s.send,s.remote,1);
        s.dvns=new address[](4);s.dvns[0]=a?address(uint160(0x002f55c492897526677c5b68fb199ea31e2c126416)):address(uint160(0x00cce466a522984415bc91338c232d98869193d46e));
        s.dvns[1]=a?address(uint160(0x00eae839784e5f6c79bbaf34b6023a2f62e134ab39)):address(uint160(0x00c8b7744afd77c3eecf310383837a07584766a51a));
        s.dvns[2]=address(uint160(0x00a7b5189bca84cd304d8553977c7c614329750d99));s.dvns[3]=address(s.dvn);
        for(uint256 i;i<4;i++)for(uint256 j=i+1;j<4;j++)if(s.dvns[i]>s.dvns[j]){(s.dvns[i],s.dvns[j])=(s.dvns[j],s.dvns[i]);}
        require(ep.isRegisteredLibrary(s.send)&&ep.isRegisteredLibrary(s.recv));
    }
    function _configure(Side memory s,address app,address remoteApp,address admin,bool sends,bool receives,bool setPeer) private {
        bytes memory cfg=abi.encode(UlnFraxtalV1(CONF,4,255,0,s.dvns,new address[](0)));
        SetConfigParam[] memory p=new SetConfigParam[](2);
        p[0]=SetConfigParam(s.remote,2,cfg);
        p[1]=SetConfigParam(s.remote,1,abi.encode(uint32(10000),address(s.executor)));
        if(sends){
            vm.prank(admin);ep.setSendLibrary(app,s.remote,s.send);
            vm.prank(admin);ep.setConfig(app,s.send,p);
            _check(s,s.send,app);
        }
        if(receives){
            (address lib,bool def)=ep.getReceiveLibrary(app,s.remote);
            if(def||lib!=s.recv){vm.prank(admin);ep.setReceiveLibrary(app,s.remote,s.recv,0);}
            SetConfigParam[] memory q=new SetConfigParam[](1);q[0]=p[0];
            vm.prank(admin);ep.setConfig(app,s.recv,q);
            _check(s,s.recv,app);
        }
        if(setPeer){vm.prank(admin);IFraxtalPeer(app).setPeer(s.remote,b32(remoteApp));}
    }
    function _check(Side memory s,address lib,address app) private view {
        UlnFraxtalV1 memory effective=IFraxtalULN(lib).getUlnConfig(app,s.remote);
        require(effective.requiredDVNCount==4&&effective.optionalDVNCount==0&&effective.optionalDVNThreshold==0&&effective.confirmations==CONF);
        require(keccak256(abi.encode(effective.requiredDVNs))==keccak256(abi.encode(s.dvns)));
        UlnFraxtalV1 memory stored=IFraxtalULN(lib).getAppUlnConfig(app,s.remote);
        require(keccak256(abi.encode(stored))==keccak256(abi.encode(UlnFraxtalV1(CONF,4,255,0,s.dvns,new address[](0)))));
    }
    function _deliver(Side memory s,address source,address target,MessagingReceipt memory receipt,bytes memory msg_) private {
        bytes memory header=abi.encodePacked(uint8(1),receipt.nonce,s.remote,b32(source),s.eid,b32(target));
        bytes32 hash=keccak256(abi.encodePacked(receipt.guid,msg_));
        Origin memory origin=Origin(s.remote,b32(source),receipt.nonce);
        IFraxtalULN lib=IFraxtalULN(s.recv);
        for(uint256 i;i<4;i++)if(s.dvns[i]!=address(s.dvn)){vm.prank(s.dvns[i]);lib.verify(header,hash,CONF);}
        vm.expectRevert();lib.commitVerification(header,hash);
        vm.expectRevert();s.dvn.attest(header,hash,CONF);
        vm.prank(verifier);s.dvn.attest(header,hash,CONF);
        lib.commitVerification(header,hash);
        ep.lzReceive(origin,target,receipt.guid,msg_,"");
        vm.expectRevert();ep.lzReceive(origin,target,receipt.guid,msg_,"");
    }
    function _send(CurveYieldCYDxFraxtalGatewayV1 g,address recipient,uint256 amount,uint256 minimum) private returns(MessagingReceipt memory){
        MessagingFee memory f=g.quoteShares(recipient,amount,minimum,options());
        return g.sendShares{value:f.nativeFee}(recipient,amount,minimum,options(),address(this));
    }
    function _sendCyd(IOFT app,uint32 dst,uint256 amount) private returns(MessagingReceipt memory r){
        SendParam memory p=SendParam(dst,b32(address(this)),amount,amount,options(),"","");
        MessagingFee memory f=app.quoteSend(p,false);
        (r,)=app.send{value:f.nativeFee}(p,f,address(this));
    }
    function testFraxtalExtension() external {
        uint256 arb=vm.createSelectFork(vm.envString("LZ_ARB_RPC"),vm.envUint("LZ_ARB_BLOCK"));
        require(block.chainid==42161);
        vm.deal(address(this),100 ether);
        Side memory a=_side(true);
        CurveYieldCYDxFraxtalGatewayV1 ax=new CurveYieldCYDxFraxtalGatewayV1(address(ep),address(this),address(arbX),burner,120,180);
        CurveYieldOFTAdapterV1 ac=new CurveYieldOFTAdapterV1(address(arbCYD),address(ep),address(this));
        require(ax.escrow()&&address(ax.token())==address(arbX));
        // Only on the isolated fork: create a fixture share balance through the actual deployed gateway authority.
        vm.prank(arbX.gateway());arbX.bridgeMint(address(this),100 ether);
        address tax1=arbX.taxRecipient1();address tax2=arbX.taxRecipient2();
        vm.prank(safe);arbX.setTransferTaxes(tax1,100,tax2,50);
        vm.prank(safe);arbX.setRequestTerms(0,120,180);
        vm.prank(safe);arbCYD.transfer(address(this),100 ether);
        uint256 fx=vm.createSelectFork(vm.envString("LZ_FRAX_RPC"),vm.envUint("LZ_FRAX_BLOCK"));
        require(block.chainid==252);vm.deal(address(this),100 ether);
        Side memory b=_side(false);
        CurveYieldCYDxFraxtalGatewayV1 bx=new CurveYieldCYDxFraxtalGatewayV1(address(ep),address(this),address(arbX),burner,120,180);
        CurveYieldOFTV1 bc=new CurveYieldOFTV1("CurveYield","CYD",address(ep),address(this));
        CurveYieldXTokenExternal t=bx.token();
        require(!bx.escrow()&&t.gateway()==address(bx)&&t.l1Address()==address(arbX)&&t.totalSupply()==0);
        SidechainFreezerV4 freezer=new SidechainFreezerV4(IERC20(address(bc)),IERC20(address(t)));
        FraxtalBurnerV1 fb=new FraxtalBurnerV1(bx);
        FraxtalFreezerReportSenderV1 fr=new FraxtalFreezerReportSenderV1(address(ep),address(this),freezer,address(reporter));
        t.setTransferTaxes(address(freezer),0,address(fb),0);t.setRequestTerms(0,120,180);
        vm.expectRevert();t.bridgeMint(address(this),1);
        vm.expectRevert();bx.prepareBurnExemption();
        _configure(b,address(bx),address(ax),address(this),true,true,true);
        _configure(b,address(bc),address(ac),address(this),true,true,true);
        _configure(b,address(fr),address(reporter),address(this),true,false,false);
        vm.selectFork(arb);
        _configure(a,address(ax),address(bx),address(this),true,true,true);
        _configure(a,address(ac),address(bc),address(this),true,true,true);
        _configure(a,address(reporter),address(fr),reporterAdmin,false,true,true);
        arbX.approve(address(ax),100 ether);arbCYD.approve(address(ac),100 ether);
        uint256 amount=10 ether+123456789012;
        uint256 net=amount-amount*100/100000-amount*50/100000;
        MessagingReceipt memory x=_send(ax,address(this),amount,net);
        require(arbX.balanceOf(address(ax))==net);
        MessagingReceipt memory c=_sendCyd(IOFT(address(ac)),30255,10 ether);
        vm.selectFork(fx);
        _deliver(b,address(ax),address(bx),x,abi.encode(address(this),net,net));
        _deliver(b,address(ac),address(bc),c,abi.encodePacked(b32(address(this)),uint64(10000000)));
        require(t.balanceOf(address(this))==net&&bc.balanceOf(address(this))==10 ether);
        t.transfer(address(freezer),1 ether);bc.transfer(address(freezer),1 ether);
        uint256 burnAmount=1 ether+12345;t.transfer(address(fb),burnAmount);
        MessagingFee memory f=fb.quoteBurn(options());
        MessagingReceipt memory burn=fb.bridgeBurn{value:f.nativeFee}(options());
        require(t.balanceOf(address(fb))==0);
        uint256 back=2 ether+98765;
        x=_send(bx,address(this),back,0);
        c=_sendCyd(IOFT(address(bc)),30110,2 ether);
        f=fr.quoteReport(options());
        MessagingReceipt memory report=fr.sendReport{value:f.nativeFee}(options());
        vm.selectFork(arb);
        ax.prepareBurnExemption();
        vm.expectRevert();ax.prepareBurnExemption();
        vm.warp(block.timestamp+120);
        uint256 beforeBurn=arbX.balanceOf(burner);
        _deliver(a,address(bx),address(ax),burn,abi.encode(burner,burnAmount,burnAmount));
        require(arbX.balanceOf(burner)==beforeBurn+burnAmount);
        uint256 beforeReturn=arbX.balanceOf(address(this));
        _deliver(a,address(bx),address(ax),x,abi.encode(address(this),back,uint256(0)));
        require(arbX.balanceOf(address(this))-beforeReturn==back-back*100/100000-back*50/100000);
        require(arbX.balanceOf(address(ax))==net-burnAmount-back);
        _deliver(a,address(bc),address(ac),c,abi.encodePacked(b32(address(this)),uint64(2000000)));
        require(arbCYD.balanceOf(address(ac))==8 ether);
        _deliver(a,address(fr),address(reporter),report,abi.encode(1 ether,1 ether));
        (uint256 frozenCyd,uint256 frozenShares)=reporter.frozenShares();
        require(frozenCyd>=1 ether&&frozenShares>=1 ether);
    }
    receive() external payable {}
}
