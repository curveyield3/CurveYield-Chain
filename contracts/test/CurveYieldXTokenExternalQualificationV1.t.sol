// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

interface VmXExternal {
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

interface WrappedNativeXExternal is IERC20Metadata {
    function deposit() external payable;
    function withdraw(uint256 amount) external;
}

contract FeeSinkExternalFixture {
    receive() external payable {}
}

contract CurveYieldXTokenExternalQualificationV1 {
    VmXExternal private constant vm = VmXExternal(address(uint160(uint256(keccak256("hevm cheat code")))));
    address private constant A = address(0xA11CE);
    address private constant B = address(0xB0B);
    address private constant C = address(0xCA11);
    CurveYieldXTokenExternal private x;
    WrappedNativeXExternal private w;
    address private sink;

    function setUp() public {
        require(block.chainid == 42161, "not the Arbitrum One development fork");
        bytes memory code = vm.getCode("out-legacy/WETH9.sol/WETH9.json");
        address deployed;
        assembly { deployed := create(0, add(code, 32), mload(code)) }
        require(deployed != address(0), "wCYD deployment failed");
        w = WrappedNativeXExternal(deployed);
        sink = address(new FeeSinkExternalFixture());
        x = new CurveYieldXTokenExternal(w, "CurveYield Vault", "CYDx", address(this), sink);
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
        require(keccak256(bytes(x.symbol())) == keccak256("CYDx"));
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
        x.setWithdrawFee(10000);
        _eq(x.withdrawFeeRate(), 10000);
        _eq(x.maxWithdraw(A), 450 ether);
        _eq(x.previewRedeem(100 ether), 90 ether);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        x.setWithdrawFee(10001);
        vm.expectRevert();
        vm.prank(A);
        x.setWithdrawFee(0);
        x.setWithdrawFee(0);
        x.setFeeRecipient(C);
        require(x.feeRecipient() == C);
        x.setFeeRecipient(sink);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        x.setFeeRecipient(address(0));
        x.transferOwnership(A);
        require(x.owner() == A);
        vm.prank(A);
        x.renounceOwnership();
        require(x.owner() == address(0));
    }

    function testUntaxedTransfersAndEscrowAllowance() public {
        x.setWithdrawFee(10000);
        vm.prank(A);
        require(x.transfer(B, 80 ether));
        _eq(x.balanceOf(A), 420 ether);
        _eq(x.balanceOf(B), 580 ether);
        _eq(x.balanceOf(sink), 0);
        _eq(x.totalSupply(), 1000 ether);
        _eq(x.totalAssets(), 1000 ether);
        vm.prank(A);
        require(x.approve(C, 80 ether));
        _eq(x.allowance(A,C), 80 ether);
        vm.prank(C);
        require(x.transferFrom(A,C,80 ether));
        _eq(x.balanceOf(C), 80 ether);
        _eq(x.allowance(A,C), 0);
        vm.prank(C);
        require(x.transfer(A,80 ether));
        _eq(x.balanceOf(C), 0);
        _eq(x.balanceOf(A), 420 ether);
        _eq(x.balanceOf(sink), 0);
        _eq(x.totalSupply(), 1000 ether);
        _eq(x.totalAssets(), 1000 ether);
    }

    function testWithdrawalSplitAndExactAssets() public {
        x.setWithdrawFee(3500);
        _eq(x.maxRedeem(A), 500 ether);
        _eq(x.maxWithdraw(A), 482.5 ether);
        _eq(x.previewRedeem(100 ether), 96.5 ether);
        uint256 before = w.balanceOf(A);
        vm.prank(A);
        _eq(x.redeem(100 ether,A,A),96.5 ether);
        _eq(w.balanceOf(A)-before,96.5 ether);
        _eq(x.balanceOf(sink),1.75 ether);
        _eq(x.totalSupply(),901.75 ether);
        _eq(x.totalAssets(),903.5 ether);
        uint256 quoted = x.previewWithdraw(10 ether);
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

    function testDelegatedExits() public {
        x.setWithdrawFee(3500);
        vm.prank(A);
        require(x.approve(C,50 ether));
        vm.prank(C);
        _eq(x.redeem(50 ether,C,A),48.25 ether);
        _eq(x.balanceOf(sink),0.875 ether);
        _eq(x.allowance(A,C),0);
        uint256 q=x.previewWithdraw(10 ether);
        vm.prank(B);
        require(x.approve(C,q));
        uint256 before=w.balanceOf(C);
        vm.prank(C);
        _eq(x.withdraw(10 ether,C,B),q);
        _eq(w.balanceOf(C)-before,10 ether);
        _eq(x.allowance(B,C),0);
    }

    function testLinearRewardUnlockAndOverlap() public {
        uint256 t=vm.getBlockTimestamp();
        vm.expectRevert();
        vm.prank(A);
        x.setRewardUnlockTime(1000);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        vm.prank(A);
        x.addRewards(100 ether);
        x.setRewardUnlockTime(1000);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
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
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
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
        CurveYieldXTokenExternal vault=new CurveYieldXTokenExternal(cyd,"CurveYield Vault","CYDx",address(this),sink);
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
}
