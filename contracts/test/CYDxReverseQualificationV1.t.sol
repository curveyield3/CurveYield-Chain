// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {CurveYieldXToken} from "../src/CurveYieldXToken.sol";
import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";
import {Burner, ICYDxBridgeToken} from "../src/Burner.sol";

interface VmReverse {
    struct Log { bytes32[] topics; bytes data; address emitter; }
    function getCode(string calldata) external view returns (bytes memory);
    function createSelectFork(string calldata) external returns (uint256);
    function activeFork() external view returns (uint256);
    function selectFork(uint256) external;
    function computeCreateAddress(address,uint256) external pure returns (address);
    function prank(address) external;
    function deal(address,uint256) external;
    function expectRevert() external;
    function mockCall(address,bytes calldata,bytes calldata) external;
    function etch(address,bytes calldata) external;
    function recordLogs() external;
    function getRecordedLogs() external returns (Log[] memory);
}
interface IWcydReverse is IERC20Metadata { function deposit() external payable; }
interface IReverseGateway {
    function counterpartGateway() external view returns (address);
    function router() external view returns (address);
    function owner() external view returns (address);
    function calculateL2TokenAddress(address) external view returns (address);
    function forceRegisterTokenToL2(address[] calldata,address[] calldata,uint256,uint256,uint256,uint256) external returns (uint256);
    function registerTokenFromL1(address[] calldata,address[] calldata) external;
    function getOutboundCalldata(address,address,address,uint256,bytes calldata) external view returns (bytes memory);
}
interface IReverseRouter {
    function getGateway(address) external view returns (address);
    function setGateways(address[] calldata,address[] calldata,uint256,uint256,uint256,uint256) external returns (uint256);
    function setGateway(address[] calldata,address[] calldata) external;
    function outboundTransfer(address,address,uint256,bytes calldata) external payable returns (bytes memory);
    function outboundTransferCustomRefund(address,address,address,uint256,uint256,uint256,bytes calldata) external payable returns (bytes memory);
}
interface IReverseSafe {
    function execTransaction(address,uint256,bytes calldata,uint8,uint256,uint256,uint256,address,address,bytes calldata) external payable returns (bool);
}
contract ReverseGatewayDeployer {
    function deploy(bytes memory code) external returns (address a) {
        assembly { a := create(0,add(code,32),mload(code)) }
        require(a != address(0));
    }
}
contract ReverseArbSysFixture {
    event Sent(address indexed destination, bytes payload);
    function sendTxToL1(address destination, bytes calldata payload) external payable returns (uint256) {
        emit Sent(destination,payload);
        return 1;
    }
}

contract CYDxReverseQualificationV1 {
    VmReverse private constant vm = VmReverse(address(uint160(uint256(keccak256("hevm cheat code")))));
    IERC20 private constant CYD = IERC20(0xcD01EE483a91177DFD70E4Feea4f9DFE150f3078);
    address private constant INBOX = 0xdE4d823525352007E64B9388d4b88Bc1cFbbA8bc;
    address private constant BRIDGE = address(uint160(0x00c1066f2cd8d340456450224c5d46921b3fbe3cad));
    address private constant OUTBOX = address(uint160(0x00f9fce1b2857e08d4cfaffd7274449b92e4ea5eea));
    address private constant EXECUTOR = address(uint160(0x00b610162fadcf2378eed64f83ab991f8eb5266752));
    address private constant PARENT_ROUTER = address(uint160(0x006a523739d9d3e794690587c0e643d221b5aeefb0));
    address private constant CHILD_ROUTER = address(uint160(0x0032675fd3705a4f9f57721cebeee0dbf755b28f91));
    address private constant SAFE = 0x47623C62f281807D615eeb4A2CEee9d97F9D3C49;
    address private constant OWNER = 0x9f2B20A772246960810045905B7daccf960eE288;
    address private constant MULTI = 0x9641d764fc13c8B624c04430C7356C1C7C8102e2;
    address private constant DEAD = 0x000000000000000000000000000000000000dEaD;
    uint256 private constant GAS = 500000;
    uint256 private constant PRICE = 3000000000000;
    uint256 private constant FEE = GAS * PRICE;
    function _alias(address a) private pure returns(address b) {
        unchecked { b = address(uint160(a)+uint160(0x1111000000000000000000000000000000001111)); }
    }
    function _single(address a) private pure returns(address[] memory arr) { arr=new address[](1);arr[0]=a; }
    function _pack(address to,bytes memory data) private pure returns(bytes memory) {
        return abi.encodePacked(uint8(0),to,uint256(0),uint256(data.length),data);
    }
    function _call(address target,bytes memory data) private {
        (bool ok,bytes memory ret)=target.call(data);
        if(!ok) assembly { revert(add(ret,32),mload(ret)) }
    }
    function _ticket(VmReverse.Log[] memory logs,address target,bytes memory payload) private pure {
        for(uint256 i;i<logs.length;++i) {
            if(logs[i].emitter!=INBOX || logs[i].topics[0]!=keccak256("InboxMessageDelivered(uint256,bytes)")) continue;
            bytes memory m=abi.decode(logs[i].data,(bytes));
            if(m.length!=288+payload.length) continue;
            uint256 dest;bytes32 h;
            assembly { dest := mload(add(m,32)) h := keccak256(add(m,320),mload(payload)) }
            if(dest==uint256(uint160(target)) && h==keccak256(payload)) return;
        }
        revert("missing exact retryable payload");
    }
    function _register(address parent,address child,address token,address vault,address burner) private {
        bytes memory a=abi.encodeCall(IReverseGateway.forceRegisterTokenToL2,(_single(token),_single(vault),GAS,PRICE,0,FEE));
        bytes memory b=abi.encodeCall(IReverseRouter.setGateways,(_single(token),_single(parent),GAS,PRICE,0,FEE));
        bytes memory funding=abi.encodeCall(IERC20.transfer,(INBOX,FEE));
        bytes memory packed=bytes.concat(_pack(address(CYD),funding),
            _pack(EXECUTOR,abi.encodeWithSignature("executeCall(address,bytes)",parent,a)),
            _pack(address(CYD),funding),
            _pack(EXECUTOR,abi.encodeWithSignature("executeCall(address,bytes)",PARENT_ROUTER,b)),
            _pack(token,abi.encodeCall(CurveYieldXTokenExternal.setTransferTaxes,(SAFE,uint16(0),burner,uint16(0)))));
        bytes memory sig=abi.encodePacked(bytes32(uint256(uint160(OWNER))),bytes32(0),uint8(1));
        vm.recordLogs();
        vm.prank(OWNER);
        require(IReverseSafe(SAFE).execTransaction(MULTI,0,abi.encodeWithSignature("multiSend(bytes)",packed),1,0,0,0,address(0),address(0),sig));
        VmReverse.Log[] memory logs=vm.getRecordedLogs();
        _ticket(logs,child,abi.encodeCall(IReverseGateway.registerTokenFromL1,(_single(token),_single(vault))));
        _ticket(logs,CHILD_ROUTER,abi.encodeCall(IReverseRouter.setGateway,(_single(token),_single(child))));
        require(IReverseGateway(parent).calculateL2TokenAddress(token)==vault);
        require(IReverseRouter(PARENT_ROUTER).getGateway(token)==parent);
        require(CurveYieldXTokenExternal(token).taxRecipient1()==SAFE && CurveYieldXTokenExternal(token).taxRecipient2()==burner);
    }

    function testParentSafeRegistrationAndBurnerTicket() public {
        require(block.chainid==42161);
        address child=address(0xC123);
        address vault=address(0xC456);
        ReverseGatewayDeployer deployer=new ReverseGatewayDeployer();
        address parent=deployer.deploy(bytes.concat(vm.getCode("out-legacy/CurveYieldL1ReverseGateway.json"),abi.encode(child,PARENT_ROUTER,INBOX,EXECUTOR)));
        require(IReverseGateway(parent).counterpartGateway()==child && IReverseGateway(parent).router()==PARENT_ROUTER && IReverseGateway(parent).owner()==EXECUTOR);
        CurveYieldXTokenExternal token=new CurveYieldXTokenExternal(parent,vault,SAFE,0,1);
        Burner burner=new Burner(ICYDxBridgeToken(address(token)));
        vm.expectRevert(); burner.bridgeBurn(GAS,PRICE);
        _register(parent,child,address(token),vault,address(burner));
        vm.mockCall(BRIDGE,abi.encodeWithSignature("activeOutbox()"),abi.encode(OUTBOX));
        vm.mockCall(OUTBOX,abi.encodeWithSignature("l2ToL1Sender()"),abi.encode(child));
        bytes memory mintPayload=abi.encodeWithSignature("finalizeInboundTransfer(address,address,address,uint256,bytes)",address(token),address(this),address(this),100 ether,abi.encode(uint256(0),bytes("")));
        vm.expectRevert(); _call(parent,mintPayload);
        vm.prank(BRIDGE); _call(parent,mintPayload);
        require(token.totalSupply()==100 ether);
        token.transfer(address(burner),60 ether);
        vm.prank(SAFE); CYD.transfer(address(this),10 ether);
        CYD.approve(address(burner),FEE);
        bytes memory payload=IReverseGateway(parent).getOutboundCalldata(address(token),address(burner),DEAD,60 ether,"");
        vm.recordLogs();burner.bridgeBurn(GAS,PRICE);
        _ticket(vm.getRecordedLogs(),child,payload);
        require(token.balanceOf(address(burner))==0 && token.totalSupply()==40 ether);
    }

    function testReverseLockReturnAndBatchedBurn() public {
        require(block.chainid==42161);
        uint256 parentFork=vm.activeFork();
        uint256 childFork=vm.createSelectFork("https://rpc.curveyield.org");
        require(block.chainid==7333);
        IWcydReverse wcyd=IWcydReverse(0xd9b468e3c5EF0F43882D6F7f3c92d3e1E5eAACdf);
        vm.deal(address(this),1000 ether);
        wcyd.deposit{value:1000 ether}();
        CurveYieldXToken vault=new CurveYieldXToken(wcyd,"CurveYield Vault","CYDx",address(this),address(this),0,0,1);
        wcyd.approve(address(vault),1000 ether);
        vault.deposit(1000 ether,address(this));
        ReverseGatewayDeployer childDeployer=new ReverseGatewayDeployer();
        address child=vm.computeCreateAddress(address(childDeployer),1);
        vm.selectFork(parentFork);
        ReverseGatewayDeployer parentDeployer=new ReverseGatewayDeployer();
        address parent=parentDeployer.deploy(bytes.concat(vm.getCode("out-legacy/CurveYieldL1ReverseGateway.json"),abi.encode(child,PARENT_ROUTER,INBOX,EXECUTOR)));
        require(IReverseGateway(parent).counterpartGateway()==child && IReverseGateway(parent).router()==PARENT_ROUTER && IReverseGateway(parent).owner()==EXECUTOR);
        CurveYieldXTokenExternal token=new CurveYieldXTokenExternal(parent,address(vault),SAFE,0,1);
        Burner burner=new Burner(ICYDxBridgeToken(address(token)));
        require(address(burner.cydx())==address(token) && burner.BURN_DESTINATION()==DEAD);
        vm.expectRevert(); burner.bridgeBurn(GAS,PRICE);
        _register(parent,child,address(token),address(vault),address(burner));
        vm.selectFork(childFork);
        require(childDeployer.deploy(bytes.concat(vm.getCode("out-legacy/CurveYieldL2ReverseGateway.json"),abi.encode(parent,CHILD_ROUTER)))==child);
        require(IReverseGateway(child).counterpartGateway()==parent && IReverseGateway(child).router()==CHILD_ROUTER);
        vault.setBridgeGateway(child);
        vault.setBridgeCounterpart(address(token));
        vault.setFees(125,125,10000);
        vm.expectRevert(); IReverseGateway(child).registerTokenFromL1(_single(address(token)),_single(address(vault)));
        vm.prank(_alias(parent));
        IReverseGateway(child).registerTokenFromL1(_single(address(token)),_single(address(vault)));
        vm.prank(_alias(PARENT_ROUTER));
        IReverseRouter(CHILD_ROUTER).setGateway(_single(address(token)),_single(child));
        require(IReverseRouter(CHILD_ROUTER).getGateway(address(token))==child);
        require(IReverseGateway(child).calculateL2TokenAddress(address(token))==address(vault));
        // Isolated forks do not carry actual ArbSys/Outbox proof state between networks.
        vm.etch(address(100),address(new ReverseArbSysFixture()).code);
        vault.approve(child,100 ether);
        bytes memory mintPayload=IReverseGateway(child).getOutboundCalldata(address(token),address(this),address(this),100 ether,"");
        vm.recordLogs();
        IReverseRouter(CHILD_ROUTER).outboundTransfer(address(token),address(this),100 ether,"");
        require(vault.balanceOf(child)==100 ether && vault.totalSupply()==1000 ether && vault.totalAssets()==1000 ether);
        VmReverse.Log[] memory logs=vm.getRecordedLogs();
        bool found;
        for(uint256 i;i<logs.length;++i) if(logs[i].emitter==address(100) && logs[i].topics[0]==keccak256("Sent(address,bytes)")) {
            require(address(uint160(uint256(logs[i].topics[1])))==parent);
            require(keccak256(abi.decode(logs[i].data,(bytes)))==keccak256(mintPayload));found=true;
        }
        require(found);
        vm.selectFork(parentFork);
        vm.mockCall(BRIDGE,abi.encodeWithSignature("activeOutbox()"),abi.encode(OUTBOX));
        vm.mockCall(OUTBOX,abi.encodeWithSignature("l2ToL1Sender()"),abi.encode(child));
        vm.expectRevert(); _call(parent,mintPayload);
        vm.prank(BRIDGE); _call(parent,mintPayload);
        require(token.totalSupply()==100 ether && token.balanceOf(address(this))==100 ether);
        token.transfer(address(burner),60 ether);
        vm.prank(SAFE); CYD.transfer(address(this),10 ether);
        CYD.approve(address(burner),FEE);
        bytes memory burnPayload=IReverseGateway(parent).getOutboundCalldata(address(token),address(burner),DEAD,60 ether,"");
        vm.recordLogs();burner.bridgeBurn(GAS,PRICE);
        _ticket(vm.getRecordedLogs(),child,burnPayload);
        require(token.balanceOf(address(burner))==0 && token.totalSupply()==40 ether);
        bytes memory returnPayload=IReverseGateway(parent).getOutboundCalldata(address(token),address(this),address(this),40 ether,"");
        CYD.transfer(INBOX,FEE);
        vm.recordLogs();
        IReverseRouter(PARENT_ROUTER).outboundTransferCustomRefund(address(token),address(this),address(this),40 ether,GAS,PRICE,abi.encode(uint256(0),bytes(""),FEE));
        _ticket(vm.getRecordedLogs(),child,returnPayload);
        require(token.totalSupply()==0);
        vm.selectFork(childFork);
        vm.expectRevert(); _call(child,burnPayload);
        vm.prank(_alias(parent)); _call(child,burnPayload);
        require(vault.balanceOf(DEAD)==0 && vault.balanceOf(child)==40 ether && vault.totalSupply()==940 ether && vault.totalAssets()==1000 ether);
        vm.prank(_alias(parent)); _call(child,returnPayload);
        require(vault.balanceOf(child)==0 && vault.balanceOf(address(this))==940 ether && vault.totalSupply()==940 ether);
        require(vault.convertToAssets(940 ether)==1000 ether);
    }
}
