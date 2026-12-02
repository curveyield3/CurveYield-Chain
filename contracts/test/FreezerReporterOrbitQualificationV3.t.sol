// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {ILayerZeroEndpointV2, Origin} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";
import {ArbitrumFreezerReporterV9, CurveYieldFreezerReporterV9, IFreezerSharesV9} from "../src/FreezerReporterV9.sol";
import {MegaFreezerV8, ICYDx, IFreezerReporter} from "../src/MegaFreezerV8.sol";
import {SidechainFreezerV4} from "../src/SidechainFreezerV4.sol";
import {CurveYieldXToken} from "../src/CurveYieldXToken.sol";
import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";

interface VmOrbitFreezerV3 {
    struct Log { bytes32[] topics; bytes data; address emitter; }
    function prank(address) external;
    function deal(address,uint256) external;
    function expectRevert() external;
    function createSelectFork(string calldata) external returns (uint256);
    function activeFork() external view returns (uint256);
    function selectFork(uint256) external;
    function recordLogs() external;
    function getRecordedLogs() external returns (Log[] memory);
}

interface IWcydV3 is IERC20Metadata { function deposit() external payable; }

contract FreezerReporterOrbitQualificationV3 {
    VmOrbitFreezerV3 private constant vm = VmOrbitFreezerV3(address(uint160(uint256(keccak256("hevm cheat code")))));
    IERC20 private constant CYD = IERC20(0xcD01EE483a91177DFD70E4Feea4f9DFE150f3078);
    address private constant INBOX = 0xdE4d823525352007E64B9388d4b88Bc1cFbbA8bc;
    address private constant BRIDGE = 0xC1066F2Cd8D340456450224c5D46921b3FbE3CAd;
    address private constant HOLDER = 0x47623C62f281807D615eeb4A2CEee9d97F9D3C49;
    address private constant ENDPOINT = 0x1a44076050125825900e736c501f859c50fE728c;
    uint32 private constant BASE = 30184;
    bytes32 private constant PEER = bytes32(uint256(12345));

    function _deliver(ArbitrumFreezerReporterV9 reporter, uint64 nonce, uint256 a, uint256 b) private {
        // Exercise the deployed Endpoint verification/dispatch path with a simulated
        // authenticated receive-library call. This is not an actual remote DVN proof.
        ILayerZeroEndpointV2 ep = ILayerZeroEndpointV2(ENDPOINT);
        (address lib,) = ep.getReceiveLibrary(address(reporter), BASE);
        Origin memory origin = Origin(BASE, PEER, nonce);
        bytes memory message = abi.encode(a,b);
        bytes32 guid = bytes32(uint256(nonce));
        vm.prank(lib);
        ep.verify(origin, address(reporter), keccak256(abi.encodePacked(guid,message)));
        ep.lzReceive(origin,address(reporter),guid,message,"");
    }

    function _publish(ArbitrumFreezerReporterV9 reporter, address receiver, uint256 nonce,
        uint256 a, uint256 b, uint256 supply) private returns (bytes memory payload) {
        uint256 gasLimit = 500000;
        uint256 gasPrice = 3000000000000;
        uint256 fee = gasLimit * gasPrice;
        uint256 oldBalance = CYD.balanceOf(BRIDGE);
        uint256 oldHolder = CYD.balanceOf(HOLDER);
        vm.prank(HOLDER);
        CYD.approve(address(reporter),fee);
        vm.recordLogs();
        vm.prank(HOLDER);
        uint256 ticket = reporter.publish(gasLimit,gasPrice);
        require(reporter.publicationNonce() == nonce && CYD.balanceOf(BRIDGE) == oldBalance+fee);
        require(CYD.balanceOf(HOLDER) == oldHolder-fee && CYD.balanceOf(address(reporter)) == 0);
        VmOrbitFreezerV3.Log[] memory logs = vm.getRecordedLogs();
        payload = abi.encodeCall(CurveYieldFreezerReporterV9.receiveSnapshot,(nonce,a,b,supply));
        address refund = HOLDER;
        if (HOLDER.code.length != 0) {
            unchecked { refund = address(uint160(HOLDER)+uint160(0x1111000000000000000000000000000000001111)); }
        }
        bytes32 expected = keccak256(abi.encodePacked(uint256(uint160(receiver)),uint256(0),fee,uint256(0),
            uint256(uint160(refund)),uint256(uint160(refund)),gasLimit,gasPrice,payload.length,payload));
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == INBOX && logs[i].topics[0] == keccak256("InboxMessageDelivered(uint256,bytes)")) {
                require(uint256(logs[i].topics[1]) == ticket);
                require(keccak256(abi.decode(logs[i].data,(bytes))) == expected);
                return payload;
            }
        }
        revert("Missing real Inbox ticket event");
    }

    function testOrbitReporter() public {
        require(block.chainid == 42161 && ENDPOINT.code.length != 0 && INBOX.code.length != 0);
        uint256 parentFork = vm.activeFork();
        // Use actual canonical CYD and existing production-derived vault/freezer
        // code on the disposable fork; no production vault address is presumed.
        vm.prank(HOLDER);
        CYD.transfer(address(this),100 ether);
        CurveYieldXTokenExternal token = new CurveYieldXTokenExternal(address(this),address(0x1234),address(this),0,1);
        token.bridgeMint(address(this),50 ether);
        SidechainFreezerV4 freezer = new SidechainFreezerV4(CYD,IERC20(address(token)));
        CYD.transfer(address(freezer),10 ether);
        token.transfer(address(freezer),20 ether);
        ArbitrumFreezerReporterV9 reporter = new ArbitrumFreezerReporterV9(ENDPOINT,address(this),IFreezerSharesV9(address(freezer)));
        uint256 supply = CYD.totalSupply();
        require(reporter.totalSupply() == supply);
        (uint256 a,uint256 b) = reporter.frozenShares();
        require(a == 10 ether && b == 20 ether);
        vm.expectRevert(); reporter.publish(500000,3000000000000);
        vm.expectRevert(); vm.prank(HOLDER); reporter.setChildReceiver(address(this));
        vm.expectRevert(); vm.prank(HOLDER); reporter.setPeer(BASE,PEER);
        vm.expectRevert(); vm.prank(HOLDER); reporter.setDelegate(HOLDER);
        reporter.setDelegate(address(this));
        reporter.setPeer(BASE,PEER);
        require(reporter.peers(BASE) == PEER && reporter.allowInitializePath(Origin(BASE,PEER,1)));
        require(!reporter.allowInitializePath(Origin(BASE,bytes32(uint256(99)),1)) && reporter.nextNonce(BASE,PEER)==0);
        vm.expectRevert(); reporter.frozenShares();
        vm.expectRevert(); reporter.lzReceive(Origin(BASE,PEER,1),bytes32(0),abi.encode(1,2),address(0),"");
        _deliver(reporter,1,3 ether,4 ether);
        (a,b) = reporter.frozenShares(); require(a==13 ether && b==24 ether);
        vm.expectRevert(); vm.prank(ENDPOINT);
        reporter.lzReceive(Origin(BASE,PEER,1),bytes32(0),abi.encode(1,2),address(0),"");
        vm.expectRevert(); vm.prank(ENDPOINT);
        reporter.lzReceive(Origin(BASE,PEER,2),bytes32(0),abi.encode(1),address(0),"");
        address parent = address(reporter);
        uint256 childFork = vm.createSelectFork("https://rpc.curveyield.org");
        require(block.chainid == 7333);
        IWcydV3 wrapped = IWcydV3(0xd9b468e3c5EF0F43882D6F7f3c92d3e1E5eAACdf);
        require(address(wrapped).code.length != 0);
        vm.deal(address(this),300 ether);
        wrapped.deposit{value:300 ether}();
        CurveYieldXToken canonical = new CurveYieldXToken(wrapped,"Fork fixture","CYDx",address(this),address(this),0,1,2);
        wrapped.approve(address(canonical),100 ether);
        canonical.deposit(100 ether,address(this));
        wrapped.transfer(address(canonical),100 ether);
        CurveYieldFreezerReporterV9 child = new CurveYieldFreezerReporterV9(parent,IERC4626(address(canonical)));
        MegaFreezerV8 mega = new MegaFreezerV8(wrapped,ICYDx(address(canonical)),address(this));
        mega.setMessagingContract(IFreezerReporter(address(child)));
        vm.expectRevert(); child.frozenBalances();
        vm.expectRevert(); child.totalSupply();
        vm.expectRevert(); child.receiveSnapshot(1,a,b,supply);
        address childAddress = address(child);
        vm.selectFork(parentFork);
        reporter.setChildReceiver(childAddress);
        bytes memory first = _publish(reporter,childAddress,1,a,b,supply);
        _deliver(reporter,2,5 ether,6 ether);
        (a,b) = reporter.frozenShares(); require(a==15 ether && b==26 ether);
        bytes memory second = _publish(reporter,childAddress,2,a,b,supply);
        reporter.setPeer(BASE,bytes32(0));
        (a,b)=reporter.frozenShares(); require(a==10 ether && b==20 ether);
        reporter.setPeer(BASE,PEER);
        vm.expectRevert(); reporter.frozenShares();
        vm.expectRevert(); vm.prank(ENDPOINT);
        reporter.lzReceive(Origin(BASE,PEER,2),bytes32(0),abi.encode(1,2),address(0),"");
        vm.selectFork(childFork);
        address aliasAddress;
        unchecked { aliasAddress = address(uint160(parent)+uint160(0x1111000000000000000000000000000000001111)); }
        // Replay exact actual Inbox payloads under the Nitro caller identity.
        // Separate fork state cannot process the real delayed message; this
        // qualifies application handling, not actual automatic Nitro redemption.
        vm.prank(aliasAddress);
        (bool ok,) = childAddress.call(second); require(ok);
        vm.prank(aliasAddress);
        (ok,) = childAddress.call(first); require(ok);
        (a,b)=child.frozenShares();
        require(a==15 ether && b==26 ether && child.totalSupply()==supply && child.lastNonce()==2);
        (a,b)=child.frozenBalances();
        require(a==15 ether && b==52 ether);
        wrapped.transfer(address(canonical),100 ether);
        (a,b)=child.frozenBalances();
        require(b==78 ether);
        MegaFreezerV8.Stats memory stats = mega.getStats();
        require(stats.globalCyd==a && stats.globalWcyd==0 && stats.globalCydxAssets==b && stats.mintedSupply==supply);
        require(stats.frozenSupply==a+b && stats.effectiveSupply==supply-a-b);
    }
}
