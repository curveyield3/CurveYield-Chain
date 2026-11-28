// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;
import {Test} from "forge-std/Test.sol";
import {VaultFactory} from "../src/contracts/VaultFactory.sol";
import {DelegatorFactory} from "../src/contracts/DelegatorFactory.sol";
import {SlasherFactory} from "../src/contracts/SlasherFactory.sol";
import {VaultConfigurator} from "../src/contracts/VaultConfigurator.sol";
import {OperatorRegistry} from "../src/contracts/OperatorRegistry.sol";
import {NetworkRegistry} from "../src/contracts/NetworkRegistry.sol";
import {OptInService} from "../src/contracts/service/OptInService.sol";
import {NetworkMiddlewareService} from "../src/contracts/service/NetworkMiddlewareService.sol";
import {OperatorNetworkSpecificDelegator} from "../src/contracts/delegator/OperatorNetworkSpecificDelegator.sol";
import {Slasher} from "../src/contracts/slasher/Slasher.sol";
import {CYDStakingVault} from "../src/contracts/vault/CYDStakingVault.sol";
import {IVault} from "../src/interfaces/vault/IVault.sol";
import {IVaultConfigurator} from "../src/interfaces/IVaultConfigurator.sol";
import {IBaseDelegator} from "../src/interfaces/delegator/IBaseDelegator.sol";
import {IOperatorNetworkSpecificDelegator} from "../src/interfaces/delegator/IOperatorNetworkSpecificDelegator.sol";
import {IBaseSlasher} from "../src/interfaces/slasher/IBaseSlasher.sol";
import {ISlasher} from "../src/interfaces/slasher/ISlasher.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface ICYDTest is IERC20 { function mint(address,uint256) external; }

contract CYDStakingVaultQualificationV1 is Test {
    address constant ENDPOINT=0x1a44076050125825900e736c501f859c50fE728c;
    uint48 constant EPOCH=14 days;
    address constant ALICE=address(0xA11CE);
    address constant BOB=address(0xB0B);
    address constant TREASURY=address(0x7777);
    ICYDTest cyd;
    CYDStakingVault vault;
    address freezer;
    address slasher;

    function _deploy(string memory artifact, bytes memory args) private returns(address deployed) {
        bytes memory code=abi.encodePacked(vm.getCode(artifact),args);
        assembly { deployed := create(0, add(code,32), mload(code)) }
        require(deployed!=address(0));
    }

    function setUp() public {
        require(block.chainid==42161);
        cyd=ICYDTest(_deploy("test/fixtures/CYDArtifact.json",abi.encode(address(this))));
        freezer=_deploy("test/fixtures/MegaFreezerArtifact.json",abi.encode(address(cyd),address(0),ENDPOINT,address(this)));
        VaultFactory vf=new VaultFactory(address(this));
        DelegatorFactory df=new DelegatorFactory(address(this));
        SlasherFactory sf=new SlasherFactory(address(this));
        vf.whitelist(address(new CYDStakingVault(address(df),address(sf),address(vf),address(cyd),freezer)));
        OperatorRegistry operators=new OperatorRegistry();
        NetworkRegistry networks=new NetworkRegistry();
        OptInService vo=new OptInService(address(operators),address(vf),"OperatorVaultOptInService");
        OptInService no=new OptInService(address(operators),address(networks),"OperatorNetworkOptInService");
        df.whitelist(address(new OperatorNetworkSpecificDelegator(address(operators),address(networks),address(vf),address(vo),address(no),address(df),0)));
        NetworkMiddlewareService middleware=new NetworkMiddlewareService(address(networks));
        sf.whitelist(address(new Slasher(address(vf),address(middleware),address(sf),0)));
        networks.registerNetwork();
        vm.prank(ALICE); operators.registerOperator();
        IVault.InitParams memory v=IVault.InitParams(address(cyd),TREASURY,EPOCH,false,false,0,address(this),address(0),address(0),address(0),address(0));
        IOperatorNetworkSpecificDelegator.InitParams memory d=IOperatorNetworkSpecificDelegator.InitParams(IBaseDelegator.BaseParams(address(this),address(0),address(this)),address(this),ALICE);
        ISlasher.InitParams memory s=ISlasher.InitParams(IBaseSlasher.BaseParams(false));
        VaultConfigurator configurator=new VaultConfigurator(address(vf),address(df),address(sf));
        (address vv,,address ss)=configurator.create(IVaultConfigurator.InitParams(1,address(this),abi.encode(v),0,abi.encode(d),true,0,abi.encode(s)));
        vault=CYDStakingVault(vv);
        slasher=ss;
        cyd.mint(ALICE,100000 ether);
        cyd.mint(BOB,100000 ether);
        vm.prank(ALICE); cyd.approve(address(vault),type(uint256).max);
        vm.prank(BOB); cyd.approve(address(vault),type(uint256).max);
        assertEq(vault.CYD(),address(cyd));
        assertEq(vault.MEGAFREEZER(),freezer);
        assertTrue(vault.isInitialized());
    }

    function testSingleAndDelegatedClaim() public {
        vm.prank(ALICE); vault.deposit(ALICE,50000 ether);
        vm.prank(BOB); vault.deposit(ALICE,10000 ether);
        assertEq(vault.activeBalanceOf(ALICE),60000 ether);
        vm.prank(ALICE); vault.withdraw(BOB,10000 ether);
        assertEq(cyd.balanceOf(freezer),0);
        vm.expectRevert(); vm.prank(BOB); vault.claim(BOB,1);
        vm.warp(block.timestamp+2*EPOCH);
        uint256 old=cyd.balanceOf(BOB);
        vm.prank(BOB); uint256 got=vault.claim(BOB,1);
        assertEq(got,9950 ether);
        assertEq(cyd.balanceOf(BOB)-old,got);
        assertEq(cyd.balanceOf(freezer),50 ether);
        assertEq(vault.activeStake(),50000 ether);
        assertTrue(vault.isWithdrawalsClaimed(1,BOB));
        vm.expectRevert(); vm.prank(BOB); vault.claim(BOB,1);
    }

    function testBatchAndRedemption() public {
        vm.prank(ALICE); vault.deposit(ALICE,50000 ether);
        vm.prank(ALICE); vault.withdraw(ALICE,10000 ether);
        vm.warp(block.timestamp+EPOCH);
        vm.prank(ALICE); vault.redeem(ALICE,10000 ether);
        vm.warp(block.timestamp+2*EPOCH);
        uint256[] memory epochs=new uint256[](2); epochs[0]=1; epochs[1]=2;
        uint256 gross=vault.withdrawalsOf(1,ALICE)+vault.withdrawalsOf(2,ALICE);
        vm.prank(ALICE); uint256 got=vault.claimBatch(BOB,epochs);
        assertEq(got,gross-gross/200);
        assertEq(cyd.balanceOf(freezer),gross/200);
        assertTrue(vault.isWithdrawalsClaimed(1,ALICE));
        assertTrue(vault.isWithdrawalsClaimed(2,ALICE));
    }

    function testPostSlashPayout() public {
        vm.prank(ALICE); vault.deposit(ALICE,50000 ether);
        vm.prank(ALICE); vault.withdraw(ALICE,50000 ether);
        // Exercise the native vault's authorized slasher callback; objective proof middleware is Phase 2.
        vm.prank(slasher); assertEq(vault.onSlash(5000 ether,uint48(block.timestamp)),5000 ether);
        assertEq(cyd.balanceOf(TREASURY),5000 ether);
        assertEq(cyd.balanceOf(freezer),0);
        vm.warp(block.timestamp+2*EPOCH);
        uint256 gross=vault.withdrawalsOf(1,ALICE);
        vm.prank(ALICE); uint256 net=vault.claim(ALICE,1);
        assertEq(net,gross-gross/200);
        assertEq(cyd.balanceOf(freezer),gross/200);
        assertEq(cyd.balanceOf(TREASURY),5000 ether);
    }
}
