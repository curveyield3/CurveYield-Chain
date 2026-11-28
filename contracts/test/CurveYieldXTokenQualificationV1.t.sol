// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {CurveYieldXToken} from "../src/CurveYieldXToken.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

interface VmX {
    function getCode(string calldata artifactPath) external view returns (bytes memory);
    function deal(address account, uint256 balance) external;
    function prank(address sender) external;
    function roll(uint256 number) external;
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

    function _eq(uint256 a, uint256 b) private pure { require(a == b, "not equal"); }

    function testDepositMintMetadataAndBacking() public {
        require(keccak256(bytes(x.name())) == keccak256("CurveYield Vault"));
        require(keccak256(bytes(x.symbol())) == keccak256("wCYDx"));
        _eq(x.decimals(), 18);
        require(x.asset() == address(w) && address(x.sushi()) == address(w));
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
        x.enter(10 ether);
        vm.prank(B);
        require(w.transfer(address(x), 100 ether));
        require(x.convertToAssets(1 ether) > 1 ether);
        _eq(x.totalAssets(), 1130 ether);
        _eq(x.totalSupply(), 1030 ether);
        vm.prank(B);
        w.withdraw(1 ether);
    }

    function testCapsAndAuthority() public {
        x.setFees(125, 125, 3500);
        _eq(x.transferTaxRate(), 125);
        _eq(x.transferBurnRate(), 125);
        _eq(x.withdrawFeeRate(), 3500);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(126, 125, 3500);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(125, 126, 3500);
        vm.expectRevert(CurveYieldXToken.InvalidConfiguration.selector);
        x.setFees(125, 125, 3501);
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
        x.leave(10 ether);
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
        require(from==A && to==B && end==start+4);
        _eq(sink.balance,0.01 ether);
        require(!x.hasActiveExemption(A,B));
        vm.roll(start);
        require(x.hasActiveExemption(A,B));
        vm.prank(A);
        x.transfer(B,10 ether);
        _eq(x.balanceOf(sink),0);
        vm.roll(end);
        require(!x.hasActiveExemption(A,B));
        address[] memory path=new address[](3);
        path[0]=A; path[1]=B; path[2]=address(0);
        x.setPath(0,path);
        _eq(x.pathCount(),1);
        vm.prank(A);
        x.transfer(B,10 ether);
        (address[] memory saved,uint256 cursor,uint256 last)=x.getPath(0);
        require(saved.length==3 && cursor==1 && last==block.number);
        _eq(x.balanceOf(sink),0);
        vm.prank(B);
        x.transfer(C,10 ether);
        _eq(x.balanceOf(sink),0.0125 ether);
        x.setPath(0,new address[](0));
        (saved,cursor,last)=x.getPath(0);
        _eq(saved.length,0);
        _eq(cursor,0);
    }
}
