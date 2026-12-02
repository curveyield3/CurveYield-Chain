// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";

interface VmXExternal {
    function prank(address sender) external;
    function deal(address,uint256) external;
    function roll(uint256) external;
    function warp(uint256) external;
    function getBlockTimestamp() external view returns (uint256);
    function expectRevert() external;
    function expectRevert(bytes4 selector) external;
}

contract CurveYieldXTokenExternalQualificationV1 {
    VmXExternal private constant vm = VmXExternal(address(uint160(uint256(keccak256("hevm cheat code")))));
    address private constant A = address(0xA11CE);
    address private constant B = address(0xB0B);
    address private constant C = address(0xCA11);
    address private constant GATEWAY = address(0xB123);
    address private constant COUNTERPART = address(0xC123);
    CurveYieldXTokenExternal private x;

    function setUp() public {
        require(block.chainid == 42161, "not the Arbitrum One development fork");
        x = new CurveYieldXTokenExternal(GATEWAY, COUNTERPART, address(this), 2, 4);
    }

    function testMetadataAndInitialization() public {
        require(keccak256(bytes(x.name())) == keccak256("CurveYield Vault"));
        require(keccak256(bytes(x.symbol())) == keccak256("CYDx"));
        require(x.decimals() == 18);
        require(x.gateway() == GATEWAY && x.l1Address() == COUNTERPART);
        require(x.totalSupply() == 0);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        new CurveYieldXTokenExternal(address(0), COUNTERPART, address(this), 2, 4);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        new CurveYieldXTokenExternal(GATEWAY, address(0), address(this), 2, 4);
    }

    function testBridgeMintBurnAndAuthority() public {
        vm.expectRevert(CurveYieldXTokenExternal.OnlyGateway.selector);
        vm.prank(A);
        x.bridgeMint(A, 100 ether);
        vm.prank(GATEWAY);
        x.bridgeMint(A, 100 ether);
        require(x.balanceOf(A) == 100 ether && x.totalSupply() == 100 ether);
        vm.expectRevert(CurveYieldXTokenExternal.OnlyGateway.selector);
        vm.prank(A);
        x.bridgeBurn(A, 25 ether);
        vm.prank(GATEWAY);
        x.bridgeBurn(A, 25 ether);
        require(x.balanceOf(A) == 75 ether && x.totalSupply() == 75 ether);
        vm.expectRevert();
        vm.prank(GATEWAY);
        x.bridgeBurn(A, 76 ether);
        vm.prank(GATEWAY);
        x.bridgeBurn(A, 75 ether);
        require(x.balanceOf(A) == 0 && x.totalSupply() == 0);
    }

    function testUntaxedTransfersAndAllowance() public {
        vm.prank(GATEWAY);
        x.bridgeMint(A, 100 ether);
        vm.prank(A);
        require(x.transfer(B, 20 ether));
        vm.prank(A);
        require(x.approve(C, 30 ether));
        vm.prank(C);
        require(x.transferFrom(A, B, 30 ether));
        require(x.balanceOf(A) == 50 ether && x.balanceOf(B) == 50 ether);
        require(x.allowance(A, C) == 0 && x.totalSupply() == 100 ether);
        vm.expectRevert();
        vm.prank(C);
        x.transferFrom(A, B, 1 ether);
    }

    function testNoVaultOrLocalBurnEntrypoints() public {
        (bool ok,) = address(x).call(abi.encodeWithSignature("deposit(uint256,address)", 1, A));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("mint(uint256,address)", 1, A));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("withdraw(uint256,address,address)", 1, A, A));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("redeem(uint256,address,address)", 1, A, A));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("addRewards(uint256)", 1));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("setWithdrawFee(uint16)", 1));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("setFees(uint16,uint16,uint16)", 1, 1, 1));
        require(!ok);
        (ok,) = address(x).call(abi.encodeWithSignature("burn(uint256)", 1));
        require(!ok);
    }
    function testTwoTaxesAndPaidExemptions() public {
        address fee = address(0xFEE);
        require(x.owner()==address(this) && x.requestFee()==0.00002 ether && x.gasFeeRecipient()==address(this));
        vm.expectRevert();
        vm.prank(A);
        x.setTransferTaxes(C,125,fee,100);
        vm.expectRevert();
        vm.prank(A);
        x.setGasFeeRecipient(fee);
        vm.expectRevert();
        vm.prank(A);
        x.setRequestTerms(0,0,1);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        x.setTransferTaxes(C,126,fee,100);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        x.setTransferTaxes(C,125,address(0),100);
        x.setTransferTaxes(C,125,address(0xBEEF),100);
        x.setGasFeeRecipient(fee);
        vm.prank(GATEWAY);
        x.bridgeMint(A,100 ether);
        vm.prank(A);
        x.transfer(B,20 ether);
        require(x.balanceOf(C)==0.025 ether && x.balanceOf(address(0xBEEF))==0.02 ether);
        require(x.balanceOf(B)==19.955 ether && x.totalSupply()==100 ether);
        vm.deal(A,1 ether);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidRequest.selector);
        vm.prank(A);
        x.requestExemption(A,B);
        vm.prank(A);
        x.requestExemption{value:0.00002 ether}(A,B);
        require(fee.balance==0.00002 ether && address(x).balance==0);
        require(!x.hasActiveExemption(A,B));
        vm.roll(block.number+2);
        require(!x.hasActiveExemption(A,B));
        uint256 start=vm.getBlockTimestamp()+2;
        vm.warp(start);
        require(x.hasActiveExemption(A,B));
        vm.prank(A);
        x.approve(B,10 ether);
        vm.prank(B);
        x.transferFrom(A,B,10 ether);
        require(x.balanceOf(B)==29.955 ether && x.balanceOf(C)==0.025 ether);
        vm.warp(start+4);
        require(!x.hasActiveExemption(A,B));
        x.setRequestTerms(0,0,1);
        vm.prank(B);
        x.requestExemption(A,B);
        require(x.hasActiveExemption(A,B) && fee.balance==0.00002 ether);
        vm.prank(A);
        x.transfer(B,10 ether);
        require(x.balanceOf(B)==39.955 ether);
        vm.prank(GATEWAY);
        x.bridgeBurn(B,10 ether);
        require(x.totalSupply()==90 ether && x.balanceOf(B)==29.955 ether);
        require(x.balanceOf(C)==0.025 ether && x.balanceOf(address(0xBEEF))==0.02 ether);
    }

}
