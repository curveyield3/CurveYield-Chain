// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ILayerZeroEndpointV2,Origin,MessagingFee,MessagingReceipt} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {SetConfigParam} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/IMessageLibManager.sol";
import {SendParam} from "@layerzerolabs/lz-evm-oapp-v2/contracts/oft/interfaces/IOFT.sol";
import {CurveYieldMessageV1,CurveYieldOFTV1,CurveYieldOFTAdapterV1,ICurveYieldMessageReceiverV1} from "../src/CurveYieldLayerZeroV1.sol";
import {CurveYieldDVNV1,CurveYieldExecutorV1,ICurveYieldReceiveULNV1} from "../src/CurveYieldLayerZeroWorkersV1.sol";

interface VmLzV1 {
    function createSelectFork(string calldata,uint256) external returns(uint256);
    function envString(string calldata) external view returns(string memory);
    function envUint(string calldata) external view returns(uint256);
    function selectFork(uint256) external;
    function deal(address,uint256) external;
    function prank(address) external;
    function expectRevert() external;
}
interface ILzCommitV1 is ICurveYieldReceiveULNV1 {
    function commitVerification(bytes calldata,bytes32) external;
    function getUlnConfig(address,uint32) external view returns(UlnConfigV1 memory);
}
struct UlnConfigV1 {
    uint64 confirmations;
    uint8 requiredDVNCount;
    uint8 optionalDVNCount;
    uint8 optionalDVNThreshold;
    address[] requiredDVNs;
    address[] optionalDVNs;
}
interface ISetPeerV1 {function setPeer(uint32,bytes32) external;}
contract FixtureTokenV1 is ERC20 {
    constructor() ERC20("Fixture","FIX") {_mint(msg.sender,100 ether);}
}
contract FixtureReceiverV1 is ICurveYieldMessageReceiverV1 {
    address public immutable messenger;
    bytes32 public last;
    constructor(address m) {messenger=m;}
    function onCurveYieldMessage(uint32 eid,address sender,bytes32 guid,bytes calldata data) external payable {
        require(msg.sender==messenger);
        last=keccak256(abi.encode(eid,sender,guid,data));
    }
}
contract CurveYieldLayerZeroQualificationV1 {
    VmLzV1 private constant vm=VmLzV1(address(uint160(uint256(keccak256("hevm cheat code")))));
    ILayerZeroEndpointV2 private constant ep=ILayerZeroEndpointV2(0x1a44076050125825900e736c501f859c50fE728c);
    address private constant verifier=address(0x1234);
    uint64 private constant CONF=20;
    struct Side {uint32 eid;uint32 remote;address send;address recv;address[] dvns;CurveYieldDVNV1 dvn;CurveYieldExecutorV1 executor;}
    function b32(address a) private pure returns(bytes32){return bytes32(uint256(uint160(a)));}
    function _side(uint32 eid,uint32 remote,address send,address recv,address google,address telekom,address lz) private returns(Side memory s){
        s.eid=eid;s.remote=remote;s.send=send;s.recv=recv;
        s.dvn=new CurveYieldDVNV1(address(this),send,recv,remote,verifier,1);
        s.executor=new CurveYieldExecutorV1(address(this),send,remote,1);
        s.dvns=new address[](4);s.dvns[0]=google;s.dvns[1]=telekom;s.dvns[2]=lz;s.dvns[3]=address(s.dvn);
        for(uint256 i;i<4;i++)for(uint256 j=i+1;j<4;j++)if(s.dvns[i]>s.dvns[j]){(s.dvns[i],s.dvns[j])=(s.dvns[j],s.dvns[i]);}
        require(ep.isRegisteredLibrary(send)&&ep.isRegisteredLibrary(recv));
        require(s.dvn.getFee(remote,CONF,address(this),"")==1);
        vm.expectRevert();s.dvn.getFee(eid,CONF,address(this),"");
        vm.expectRevert();vm.prank(verifier);s.dvn.setFee(7);
        s.dvn.setFee(2);require(s.dvn.fee()==2);
        s.dvn.setVerifier(address(0x4321));s.dvn.setVerifier(verifier);
        vm.expectRevert();s.executor.assignJob(remote,address(this),1,"");
    }
    function _configure(Side memory s,address app,address remoteApp) private {
        ep.setSendLibrary(app,s.remote,s.send);
        ep.setReceiveLibrary(app,s.remote,s.recv,0);
        bytes memory cfg=abi.encode(UlnConfigV1(CONF,4,255,0,s.dvns,new address[](0)));
        SetConfigParam[] memory p=new SetConfigParam[](2);
        p[0]=SetConfigParam(s.remote,2,cfg);
        p[1]=SetConfigParam(s.remote,1,abi.encode(uint32(10000),address(s.executor)));
        ep.setConfig(app,s.send,p);
        SetConfigParam[] memory q=new SetConfigParam[](1);q[0]=p[0];ep.setConfig(app,s.recv,q);
        for(uint256 k;k<2;k++){
            UlnConfigV1 memory effective=ILzCommitV1(k==0?s.send:s.recv).getUlnConfig(app,s.remote);
            require(effective.requiredDVNCount==4&&effective.optionalDVNCount==0&&effective.optionalDVNThreshold==0&&effective.confirmations==CONF);
            require(keccak256(abi.encode(effective.requiredDVNs))==keccak256(abi.encode(s.dvns)));
        }
        ISetPeerV1(app).setPeer(s.remote,b32(remoteApp));
    }
    function _deliver(Side memory s,address source,address target,MessagingReceipt memory receipt,bytes memory msg_) private {
        bytes memory header=abi.encodePacked(uint8(1),receipt.nonce,s.remote,b32(source),s.eid,b32(target));
        bytes32 hash=keccak256(abi.encodePacked(receipt.guid,msg_));
        Origin memory origin=Origin(s.remote,b32(source),receipt.nonce);
        ILzCommitV1 lib=ILzCommitV1(s.recv);
        for(uint256 i;i<4;i++)if(s.dvns[i]!=address(s.dvn)){vm.prank(s.dvns[i]);lib.verify(header,hash,CONF);}
        vm.expectRevert();lib.commitVerification(header,hash);
        vm.expectRevert();ep.lzReceive(origin,target,receipt.guid,msg_,"");
        vm.expectRevert();s.dvn.attest(header,hash,CONF);
        vm.prank(verifier);s.dvn.attest(header,hash,CONF-1);
        vm.expectRevert();lib.commitVerification(header,hash);
        vm.prank(verifier);s.dvn.attest(header,hash,CONF);
        lib.commitVerification(header,hash);
        ep.lzReceive(origin,target,receipt.guid,msg_,"");
        vm.expectRevert();ep.lzReceive(origin,target,receipt.guid,msg_,"");
    }
    function _message(CurveYieldMessageV1 m,uint32 dst,address to,bytes memory data) private returns(MessagingReceipt memory r) {
        // Type-3 options: executor worker 1, option size 17, lzReceive option 1, uint128 gas.
        bytes memory options=abi.encodePacked(uint16(3),uint8(1),uint16(17),uint8(1),uint128(200000));
        MessagingFee memory fee=m.quoteMessage(dst,to,data,options);
        r=m.sendMessage{value:fee.nativeFee}(dst,to,data,options);
    }
    function _token(address app,uint32 dst,uint256 amount) private returns(MessagingReceipt memory r) {
        SendParam memory p=SendParam(dst,b32(address(this)),amount,amount,abi.encodePacked(uint16(3),uint8(1),uint16(17),uint8(1),uint128(200000)),"","");
        CurveYieldOFTV1 o=CurveYieldOFTV1(app);
        MessagingFee memory f=o.quoteSend(p,false);
        (r,)=o.send{value:f.nativeFee}(p,f,address(this));
    }
    function testBothDirectionsFourRequired() external {
        uint256 arb=vm.createSelectFork(vm.envString("LZ_ARB_RPC"),vm.envUint("LZ_ARB_BLOCK"));
        require(block.chainid==42161);
        vm.deal(address(this),10 ether);
        Side memory a=_side(30110,30184,0x975bcD720be66659e3EB3C0e4F1866a3020E493A,0x7B9E184e07a6EE1aC23eAe0fe8D6Be2f663f05e6,0xD56e4eAb23cb81f43168F9F45211Eb027b9aC7cc,0xEae839784e5F6C79bBaf34b6023a2f62e134AB39,address(uint160(0x002f55c492897526677c5b68fb199ea31e2c126416)));
        CurveYieldMessageV1 am=new CurveYieldMessageV1(address(ep),address(this));
        FixtureReceiverV1 ar=new FixtureReceiverV1(address(am));
        FixtureTokenV1 original=new FixtureTokenV1();
        CurveYieldOFTAdapterV1 adapter=new CurveYieldOFTAdapterV1(address(original),address(ep),address(this));
        uint256 base=vm.createSelectFork(vm.envString("LZ_BASE_RPC"),vm.envUint("LZ_BASE_BLOCK"));
        require(block.chainid==8453);
        vm.deal(address(this),10 ether);
        Side memory b=_side(30184,30110,0xB5320B0B3a13cC860893E2Bd79FCd7e13484Dda2,0xc70AB6f32772f59fBfc23889Caf4Ba3376C84bAf,0xD56e4eAb23cb81f43168F9F45211Eb027b9aC7cc,0xc2A0C36f5939A14966705c7Cec813163FaEEa1F0,address(uint160(0x009e059a54699a285714207b43b055483e78faac25)));
        CurveYieldMessageV1 bm=new CurveYieldMessageV1(address(ep),address(this));
        FixtureReceiverV1 br=new FixtureReceiverV1(address(bm));
        CurveYieldOFTV1 oft=new CurveYieldOFTV1("Fixture","FIX",address(ep),address(this));
        require(oft.totalSupply()==0);
        _configure(b,address(bm),address(am));_configure(b,address(oft),address(adapter));
        vm.selectFork(arb);
        _configure(a,address(am),address(bm));_configure(a,address(adapter),address(oft));
        bytes memory data=hex"123456";
        MessagingReceipt memory m=_message(am,30184,address(br),data);
        original.approve(address(adapter),10 ether);
        MessagingReceipt memory t=_token(address(adapter),30184,10 ether);
        require(original.balanceOf(address(adapter))==10 ether);
        vm.selectFork(base);
        _deliver(b,address(am),address(bm),m,abi.encode(address(this),address(br),data));
        require(br.last()==keccak256(abi.encode(uint32(30110),address(this),m.guid,data)));
        _deliver(b,address(adapter),address(oft),t,abi.encodePacked(b32(address(this)),uint64(10000000)));
        require(oft.totalSupply()==10 ether&&oft.balanceOf(address(this))==10 ether);
        m=_message(bm,30110,address(ar),data);
        t=_token(address(oft),30110,10 ether);
        require(oft.totalSupply()==0);
        vm.selectFork(arb);
        _deliver(a,address(bm),address(am),m,abi.encode(address(this),address(ar),data));
        require(ar.last()==keccak256(abi.encode(uint32(30184),address(this),m.guid,data)));
        _deliver(a,address(oft),address(adapter),t,abi.encodePacked(b32(address(this)),uint64(10000000)));
        require(original.balanceOf(address(adapter))==0&&original.balanceOf(address(this))==100 ether);
    }
    receive() external payable {}
}
