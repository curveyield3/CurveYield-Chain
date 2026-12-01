// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {CurveYieldXTokenExternal} from "../src/CurveYieldXTokenExternal.sol";

interface VmXExternal {
    function prank(address sender) external;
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
        x = new CurveYieldXTokenExternal(GATEWAY, COUNTERPART);
    }

    function testMetadataAndInitialization() public {
        require(keccak256(bytes(x.name())) == keccak256("CurveYield Vault"));
        require(keccak256(bytes(x.symbol())) == keccak256("CYDx"));
        require(x.decimals() == 18);
        require(x.gateway() == GATEWAY && x.l1Address() == COUNTERPART);
        require(x.totalSupply() == 0);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        new CurveYieldXTokenExternal(address(0), COUNTERPART);
        vm.expectRevert(CurveYieldXTokenExternal.InvalidConfiguration.selector);
        new CurveYieldXTokenExternal(GATEWAY, address(0));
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

    function testNoVaultOrTaxEntrypoints() public {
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
        (ok,) = address(x).call(abi.encodeWithSignature("requestExemption(address,address)", A, B));
        require(!ok);
    }
}
