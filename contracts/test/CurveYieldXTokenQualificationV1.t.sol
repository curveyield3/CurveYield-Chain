// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {CurveYieldXToken} from "../src/CurveYieldXToken.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

interface VmX {
    function getCode(string calldata artifactPath) external view returns (bytes memory);
    function deal(address account, uint256 balance) external;
    function prank(address sender) external;
    function roll(uint256 number) external;
    function warp(uint256 timestamp) external;
    function getBlockTimestamp() external view returns (uint256);
    function createSelectFork(string calldata url) external returns (uint256);
    function expectRevert() external;
    function expectRevert(bytes4 selector) external;
}

interface WrappedNativeX is IERC20Metadata {
    function deposit() external payable;
    function withdraw(uint256 amount) external;
}

contract FeeSinkFixture {
    receive() external payable {}
}

contract CurveYieldXTokenQualificationV1 {
    VmX private constant vm = VmX(address(uint160(uint256(keccak256("hevm cheat code")))));
    address private constant A = address(0xA11CE);
    address private constant B = address(0xB0B);
    address private constant C = address(0xCA11);
    CurveYieldXToken private x;
    WrappedNativeX private w;
    address private sink;

    function setUp() public {
        require(block.chainid == 42161, "not the Arbitrum One development fork");
        bytes memory code = vm.getCode("out-legacy/WETH9.sol/WETH9.json");
        address deployed;
        assembly { deployed := create(0, add(code, 32), mload(code)) }
        require(deployed != address(0), "wCYD deployment failed");
        w = WrappedNativeX(deployed);
        sink = address(new FeeSinkFixture());
        x = new CurveYieldXToken(w, "CurveYield Vault", "wCYDx", address(this), sink, 0.01 ether, 2, 4);
        _fund(A);
        _fund(B);
    }

    function _fund(address holder) private {
        vm.deal(holder, 2000 ether);
        vm.prank(holder);
        w.deposit{value: 1000 ether}();
        vm.prank(holder);
        w.approve(address(x), type(uint256).max);
        vm.prank(holder);
        require(x.deposit(500 ether, holder) == 500 ether);
    }

    error Unequal(uint256 actual, uint256 expected);
    function _eq(uint256 a, uint256 b) private pure { if (a != b) revert Unequal(a,b); }

    function testDepositMintMetadataAndBacking() public {
        require(keccak256(bytes(x.name())) == keccak256("CurveYield Vault"));
        require(keccak256(bytes(x.symbol())) == keccak256("wCYDx"));
        _eq(x.decimals(), 18);
        require(x.asset() == address(w));
        require(x.owner() == address(this) && x.feeRecipient() == sink);
        _eq(x.totalAssets(), 1000 ether);
        _eq(x.totalSupply(), 1000 ether);
        _eq(x.maxDeposit(A), type(uint256).max);
        _eq(x.maxDeposit(address(0)), 0);
        _eq(x.maxMint(A), type(uint256).max);
        _eq(x.maxMint(address(0)), 0);
        _eq(x.convertToShares(20 ether), 20 ether);
        _eq(x.previewDeposit(20 ether), 20 ether);
        _eq(x.previewMint(20 ether), 20 ether);
        vm.prank(A);
        _eq(x.mint(20 ether, A), 20 ether);
        vm.prank(A);
        x.deposit(10 ether, A);
        vm.prank(B);
        require(w.transfer(address(x), 100 ether));
        require(x.convertToAssets(1 ether) > 1 ether);
        _eq(x.totalAssets(), 1130 ether);
        _eq(x.totalSupply(), 1030 ether);
        vm.prank(B);
        w.withdraw(1 ether);
    }

    function testCapsAndAuthority() public {
        x.setFees(125, 125, 10000);
        _eq(x.transferTaxRate(), 125);
        _eq(x.transferBurnRate(), 125);
        _eq(x.withdrawFeeRate(), 10000);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(126, 125, 10000);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(125, 126, 10000);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(125, 125, 10001);
        vm.expectRevert();
        vm.prank(A);
        x.setFees(0, 0, 0);
        vm.expectRevert();
        vm.prank(A);
        x.setWithdrawFeeExempt(A, true);
        x.setWithdrawFeeExempt(A, true);
        require(x.withdrawFeeExempt(A));
        x.setWithdrawFeeExempt(A, false);
        require(!x.withdrawFeeExempt(A));
        x.setFees(0, 0, 0);
        x.setFeeRecipient(C);
        require(x.feeRecipient() == C);
        x.setFeeRecipient(sink);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFeeRecipient(address(0));
        x.transferOwnership(A);
        require(x.owner() == A);
        vm.prank(A);
        x.renounceOwnership();
        require(x.owner() == address(0));
    }

    function testTransferTaxBurnAndDelegation() public {
        x.setFees(125, 125, 0);
        vm.prank(A);
        require(x.transfer(B, 80 ether));
        _eq(x.balanceOf(A), 420 ether);
        _eq(x.balanceOf(B), 579.8 ether);
        _eq(x.balanceOf(sink), 0.1 ether);
        _eq(x.totalSupply(), 999.9 ether);
        _eq(x.totalAssets(), 1000 ether);
        require(x.convertToAssets(1 ether) > 1 ether);
        vm.prank(A);
        require(x.approve(C, 80 ether));
        _eq(x.allowance(A,C), 80 ether);
        vm.prank(C);
        require(x.transferFrom(A,B,80 ether));
        _eq(x.allowance(A,C), 0);
        _eq(x.balanceOf(sink), 0.2 ether);
        _eq(x.totalSupply(), 999.8 ether);
    }

    function testWithdrawalSplitAndExactAssets() public {
        x.setFees(0, 0, 3500);
        _eq(x.maxRedeem(A), 500 ether);
        _eq(x.maxWithdraw(A), 482.5 ether);
        _eq(x.previewRedeem(100 ether), 96.5 ether);
        _eq(x.previewRedeemFor(100 ether,A), 96.5 ether);
        uint256 before = w.balanceOf(A);
        vm.prank(A);
        _eq(x.redeem(100 ether,A,A),96.5 ether);
        _eq(w.balanceOf(A)-before,96.5 ether);
        _eq(x.balanceOf(sink),1.75 ether);
        _eq(x.totalSupply(),901.75 ether);
        _eq(x.totalAssets(),903.5 ether);
        uint256 quoted = x.previewWithdrawFor(10 ether,A);
        _eq(x.previewWithdraw(10 ether),quoted);
        uint256 fee = quoted - quoted * 96500 / 100000;
        uint256 previous = x.balanceOf(sink);
        uint256 supply = x.totalSupply();
        before = w.balanceOf(B);
        vm.prank(A);
        _eq(x.withdraw(10 ether,B,A),quoted);
        _eq(w.balanceOf(B)-before,10 ether);
        _eq(x.balanceOf(sink)-previous,fee/2);
        _eq(supply-x.totalSupply(),quoted-fee/2);
    }

    function testCurrentHolderWhitelistAndDelegatedExits() public {
        x.setFees(0,0,3500);
        x.setWithdrawFeeExempt(B,true);
        _eq(x.maxWithdraw(B),500 ether);
        _eq(x.previewRedeemFor(50 ether,B),50 ether);
        _eq(x.previewWithdrawFor(50 ether,B),50 ether);
        vm.prank(A);
        require(x.transfer(B,50 ether));
        vm.prank(B);
        require(x.approve(C,50 ether));
        vm.prank(C);
        _eq(x.redeem(50 ether,C,B),50 ether);
        _eq(x.balanceOf(sink),0);
        vm.prank(A);
        require(x.approve(B,50 ether));
        vm.prank(B);
        _eq(x.redeem(50 ether,B,A),48.25 ether);
        _eq(x.balanceOf(sink),0.875 ether);
        vm.prank(B);
        require(x.transfer(A,10 ether));
        require(x.previewRedeemFor(10 ether,A) < x.convertToAssets(10 ether));
        uint256 q=x.previewWithdrawFor(10 ether,B);
        vm.prank(B);
        _eq(x.withdraw(10 ether,C,B),q);
        _eq(x.balanceOf(sink),0.875 ether);
        x.setWithdrawFeeExempt(B,false);
        uint256 feesBefore=x.balanceOf(sink);
        vm.prank(B);
        x.redeem(10 ether, B, B);
        require(x.balanceOf(sink)>feesBefore);
    }

    function testRequestAndPathExemptions() public {
        x.setFees(125,125,0);
        x.setRequestTerms(0.01 ether,2,4);
        _eq(x.requestFee(),0.01 ether);
        _eq(x.requestDelay(),2);
        _eq(x.requestDuration(),4);
        vm.prank(A);
        x.requestExemption{value:0.01 ether}(A,B);
        (address from,address to,uint256 start,uint256 end)=x.requests(A);
        require(from==A && to==B && start==vm.getBlockTimestamp()+2 && end==start+4);
        _eq(sink.balance,0);
        _eq(x.balanceOf(sink),0.005 ether);
        _eq(x.totalAssets(),1000.01 ether);
        _eq(x.totalSupply(),1000.005 ether);
        require(!x.hasActiveExemption(A,B));
        vm.roll(block.number+2);
        require(!x.hasActiveExemption(A,B));
        vm.warp(start);
        require(x.hasActiveExemption(A,B));
        vm.prank(A);
        x.transfer(B,10 ether);
        _eq(x.balanceOf(sink),0.005 ether);
        vm.warp(end);
        require(!x.hasActiveExemption(A,B));
        address[] memory path=new address[](3);
        path[0]=A; path[1]=B; path[2]=address(0);
        x.setPath(0,path);
        _eq(x.pathCount(),1);
        vm.prank(A);
        x.transfer(B,10 ether);
        (address[] memory saved,uint256 cursor,uint256 last)=x.getPath(0);
        require(saved.length==3 && cursor==1 && last==block.number);
        _eq(x.balanceOf(sink),0.005 ether);
        vm.prank(B);
        x.transfer(C,10 ether);
        _eq(x.balanceOf(sink),0.0175 ether);
        x.setPath(0,new address[](0));
        (saved,cursor,last)=x.getPath(0);
        _eq(saved.length,0);
        _eq(cursor,0);
    }

    function testLinearRewardUnlockAndOverlap() public {
        uint256 t=vm.getBlockTimestamp();
        vm.expectRevert();
        vm.prank(A);
        x.setRewardUnlockTime(1000);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        vm.prank(A);
        x.addRewards(100 ether);
        x.setRewardUnlockTime(1000);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        vm.prank(A);
        x.addRewards(0);
        vm.prank(A);
        x.addRewards(100 ether);
        _eq(x.totalSupply(),1000 ether);
        _eq(x.totalAssets(),1000 ether);
        _eq(x.lockedRewards(),100 ether);
        _eq(x.rewardUnlockEnd(),t+1000);
        vm.warp(t+400);
        _eq(x.totalAssets(),1040 ether);
        _eq(x.convertToAssets(1 ether),1.04 ether);
        _eq(x.lockedRewards(),60 ether);
        vm.prank(B);
        x.addRewards(60 ether);
        _eq(x.rewardUnlockEnd(),t+1200);
        _eq(x.totalAssets(),1040 ether);
        _eq(x.lockedRewards(),120 ether);
        x.setRewardUnlockTime(200);
        _eq(x.rewardUnlockTime(),200);
        _eq(x.rewardUnlockEnd(),t+1200);
        vm.warp(t+800);
        _eq(x.totalAssets(),1100 ether);
        vm.prank(A);
        x.addRewards(60 ether);
        _eq(x.rewardUnlockEnd(),t+1100);
        _eq(x.totalAssets(),1100 ether);
        _eq(x.lockedRewards(),120 ether);
        vm.warp(t+950);
        _eq(x.totalAssets(),1160 ether);
        _eq(x.convertToAssets(1 ether),1.16 ether);
        vm.warp(t+1100);
        _eq(x.totalAssets(),1220 ether);
        _eq(x.lockedRewards(),0);
        x.setRewardUnlockTime(0);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        vm.prank(B);
        x.addRewards(1 ether);
    }

    function testRewardReserveDuringMintWithdrawAndFullExit() public {
        uint256 t=vm.getBlockTimestamp();
        x.setRewardUnlockTime(100);
        vm.prank(A);
        x.addRewards(100 ether);
        vm.warp(t+50);
        _eq(x.lockedRewards(),50 ether);
        _eq(x.previewMint(100 ether),105 ether);
        vm.prank(B);
        _eq(x.mint(100 ether,B),105 ether);
        _eq(x.convertToAssets(1 ether),1.05 ether);
        vm.prank(B);
        _eq(x.withdraw(105 ether,B,B),100 ether);
        _eq(x.totalAssets(),1050 ether);
        _eq(x.lockedRewards(),50 ether);
        vm.prank(A);
        _eq(x.redeem(500 ether,A,A),525 ether);
        vm.prank(B);
        _eq(x.redeem(500 ether,B,B),525 ether);
        _eq(x.totalSupply(),0);
        _eq(x.totalAssets(),0);
        _eq(w.balanceOf(address(x)),50 ether);
        vm.prank(A);
        _eq(x.deposit(100 ether,A),100 ether);
        _eq(x.totalAssets(),100 ether);
        vm.warp(t+100);
        _eq(x.totalAssets(),150 ether);
        _eq(x.convertToAssets(1 ether),1.5 ether);
        vm.prank(A);
        _eq(x.redeem(100 ether,A,A),150 ether);
        _eq(w.balanceOf(address(x)),0);
    }

    function testRewardUnlockActualArbitrumCYD() public {
        IERC20Metadata cyd=IERC20Metadata(0xcD01EE483a91177DFD70E4Feea4f9DFE150f3078);
        address holder=0x47623C62f281807D615eeb4A2CEee9d97F9D3C49;
        require(cyd.decimals()==18);
        vm.prank(holder);
        require(cyd.transfer(address(this),1100 ether));
        CurveYieldXToken vault=new CurveYieldXToken(cyd,"CurveYield Vault","CYDx",address(this),sink,0,0,1);
        require(cyd.approve(address(vault),1100 ether));
        _eq(vault.deposit(1000 ether,address(this)),1000 ether);
        vault.setRewardUnlockTime(100);
        uint256 t=vm.getBlockTimestamp();
        vault.addRewards(100 ether);
        _eq(vault.convertToAssets(1 ether),1 ether);
        vm.warp(t+50);
        _eq(vault.convertToAssets(1 ether),1.05 ether);
        _eq(vault.redeem(500 ether,address(this),address(this)),525 ether);
        _eq(vault.lockedRewards(),50 ether);
        vm.warp(t+100);
        _eq(vault.redeem(500 ether,address(this),address(this)),575 ether);
        _eq(cyd.balanceOf(address(vault)),0);
    }

    function testRewardUnlockActualCurveYieldWCYD() public {
        vm.createSelectFork("https://rpc.curveyield.org");
        require(block.chainid==7333);
        WrappedNativeX wcyd=WrappedNativeX(0xd9b468e3c5EF0F43882D6F7f3c92d3e1E5eAACdf);
        require(wcyd.decimals()==18);
        vm.deal(address(this),1100 ether);
        wcyd.deposit{value:1100 ether}();
        CurveYieldXToken vault=new CurveYieldXToken(wcyd,"CurveYield Vault","CYDx",address(this),address(this),0,0,1);
        require(wcyd.approve(address(vault),1100 ether));
        _eq(vault.deposit(1000 ether,address(this)),1000 ether);
        vault.setRewardUnlockTime(100);
        uint256 t=vm.getBlockTimestamp();
        vault.addRewards(100 ether);
        _eq(vault.convertToAssets(1 ether),1 ether);
        vm.warp(t+50);
        _eq(vault.convertToAssets(1 ether),1.05 ether);
        _eq(vault.redeem(500 ether,address(this),address(this)),525 ether);
        _eq(vault.lockedRewards(),50 ether);
        vm.warp(t+100);
        _eq(vault.redeem(500 ether,address(this),address(this)),575 ether);
        _eq(wcyd.balanceOf(address(vault)),0);
    }

    function testBridgeDeadAddressBurn() public {
        vm.createSelectFork("https://rpc.curveyield.org");
        require(block.chainid == 7333);
        WrappedNativeX wcyd = WrappedNativeX(0xd9b468e3c5EF0F43882D6F7f3c92d3e1E5eAACdf);
        CurveYieldXToken vault = new CurveYieldXToken(wcyd,"CurveYield Vault","CYDx",address(this),sink,0,0,1);
        address dead = 0x000000000000000000000000000000000000dEaD;
        vm.deal(address(this),1000 ether);
        wcyd.deposit{value:1000 ether}();
        require(wcyd.approve(address(vault),1000 ether));
        vault.deposit(1000 ether,address(this));
        require(vault.transfer(C,300 ether));
        vault.setFees(125,125,10000);
        require(vault.bridgeGateway() == address(0));
        vm.expectRevert();
        vm.prank(A);
        vault.setBridgeGateway(C);
        vault.setBridgeGateway(C);
        require(vault.bridgeGateway() == C);
        vm.expectRevert();
        vm.prank(A);
        vault.setBridgeCounterpart(B);
        vault.setBridgeCounterpart(B);
        require(vault.l1Address() == B);
        // Only actual gateway operations are exempt; lock and release preserve supply/PPS.
        require(vault.approve(C,100 ether));
        vm.prank(C);
        require(vault.transferFrom(address(this),C,100 ether));
        _eq(vault.balanceOf(C),400 ether);
        _eq(vault.totalSupply(),1000 ether);
        vm.prank(C);
        require(vault.transfer(address(this),100 ether));
        _eq(vault.balanceOf(C),300 ether);
        _eq(vault.totalSupply(),1000 ether);
        _eq(vault.totalAssets(),1000 ether);

        vm.prank(C);
        require(vault.transfer(dead,100 ether));
        _eq(vault.balanceOf(dead),0);
        _eq(vault.balanceOf(C),200 ether);
        _eq(vault.balanceOf(sink),0);
        _eq(vault.totalSupply(),900 ether);
        _eq(vault.totalAssets(),1000 ether);
        _eq(vault.convertToAssets(9 ether),10 ether);

        // Ordinary holders and approved spenders cannot invoke the gateway-only interception.
        require(vault.transfer(dead,80 ether));
        _eq(vault.balanceOf(dead),79.8 ether);
        _eq(vault.totalSupply(),899.9 ether);
        vm.prank(C);
        require(vault.approve(B,80 ether));
        vm.prank(B);
        require(vault.transferFrom(C,dead,80 ether));
        _eq(vault.balanceOf(dead),159.6 ether);
        _eq(vault.totalSupply(),899.8 ether);
        _eq(vault.balanceOf(sink),0.2 ether);
        vm.expectRevert();
        vm.prank(C);
        vault.transfer(dead,121 ether);
        _eq(vault.balanceOf(C),120 ether);
        _eq(vault.totalAssets(),1000 ether);

        // Disable interception without changing ordinary transfer behavior.
        vault.setBridgeGateway(address(0));
        vm.prank(C);
        require(vault.transfer(dead,80 ether));
        _eq(vault.balanceOf(dead),239.4 ether);
        _eq(vault.totalSupply(),899.7 ether);
        _eq(vault.totalAssets(),1000 ether);
    }

    function testNativeRequestFeeActualCurveYield() public {
        vm.createSelectFork("https://rpc.curveyield.org");
        require(block.chainid == 7333);
        WrappedNativeX wcyd = WrappedNativeX(0xd9b468e3c5EF0F43882D6F7f3c92d3e1E5eAACdf);
        CurveYieldXToken vault = new CurveYieldXToken(wcyd,"CurveYield Vault","CYDx",address(this),sink,3 ether,0,1);
        vm.deal(address(this),1010 ether);
        wcyd.deposit{value:1000 ether}();
        wcyd.approve(address(vault),1000 ether);
        vault.deposit(1000 ether,address(this));
        vm.expectRevert();
        vm.prank(A);
        vault.setGasFeeRecipient(C);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        vault.setGasFeeRecipient(address(0));
        vault.setGasFeeRecipient(C);
        vault.setFees(125,125,0);
        require(vault.gasFeeRecipient()==C && vault.feeRecipient()==sink && vault.requestFee()==3 ether);
        vm.expectRevert(CurveYieldXToken.InvalidRequest.selector);
        vault.requestExemption{value:2 ether}(address(this),B);
        vault.requestExemption{value:3 ether}(address(this),B);
        _eq(vault.balanceOf(C),1.5 ether);
        _eq(vault.balanceOf(sink),0);
        _eq(vault.totalSupply(),1001.5 ether);
        _eq(vault.totalAssets(),1003 ether);
        _eq(wcyd.balanceOf(address(vault)),1003 ether);
        _eq(address(vault).balance,0);
        require(vault.convertToAssets(1 ether)>1 ether);
        require(vault.hasActiveExemption(address(this),B));
        vault.transfer(B,10 ether);
        _eq(vault.balanceOf(B),10 ether);
        vm.warp(vm.getBlockTimestamp()+1);
        require(!vault.hasActiveExemption(address(this),B));
        vault.setRequestTerms(0,0,1);
        vault.requestExemption(address(this),B);
        _eq(vault.totalSupply(),1001.5 ether);
        _eq(vault.totalAssets(),1003 ether);
        _eq(vault.balanceOf(C),1.5 ether);
        require(vault.hasActiveExemption(address(this),B));
        // The next paid request uses the live PPS rather than minting one share per CYD.
        vault.setRequestTerms(3 ether,0,1);
        uint256 shares=vault.previewDeposit(3 ether);
        vault.requestExemption{value:3 ether}(address(this),B);
        _eq(vault.balanceOf(C),1.5 ether+shares/2);
        _eq(vault.totalSupply(),1001.5 ether+shares/2);
        _eq(vault.totalAssets(),1006 ether);
    }

}
