// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;
import {FreezerCustody, PermanentFreezer, MegaFreezer, NativeFeeFreezerSettlement} from "../src/PermanentFreezer.sol";
import {CurveYield} from "../src/CurveYield.sol";
import {CurveYieldXToken} from "../src/CurveYieldXToken.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {Origin, MessagingFee, MessagingReceipt} from "@layerzerolabs/lz-evm-protocol-v2/contracts/interfaces/ILayerZeroEndpointV2.sol";

interface VmFreezer {
    function prank(address) external;
    function deal(address,uint256) external;
    function expectRevert() external;
    function etch(address,bytes calldata) external;
    function etch(address,bytes calldata) external;
}

contract ScalarOracleFixture {
    uint256 public quote = 1234567;
    function price_oracle() external view returns(uint256) { return quote; }
    function setQuote(uint256 q) external { quote = q; }
    function negative() external pure returns(int256) { return -1; }
    function malformed() external pure returns(uint256,uint256) { return (1,2); }
    function fail() external pure returns(uint256) { revert(); }
}

// Isolated ABI/value fixture only; actual child outbox finalization requires native Nitro.
contract ArbSysWithdrawalFixture {
    address public destination;
    uint256 public amount;
    uint256 public count;
    bool public reject;
    function setReject(bool value) external { reject = value; }
    function withdrawEth(address to) external payable returns (uint256) {
        require(!reject);
        destination = to;
        amount = msg.value;
        return count++;
    }
}

contract PermanentFreezerQualificationV1 {
    VmFreezer private constant vm=VmFreezer(address(uint160(uint256(keccak256("hevm cheat code")))));
    address private constant ENDPOINT=0x1a44076050125825900e736c501f859c50fE728c;
    address private constant HOLDER=address(0xA11CE);
    uint32 private constant ETH_EID=30101;
    CurveYield private cyd;
    CurveYieldXToken private vault;
    MegaFreezer private home;
    PermanentFreezer private remote;
    ScalarOracleFixture private oracle;

    function setUp() public {
        require(block.chainid==42161 && ENDPOINT.code.length!=0);
        cyd=new CurveYield(address(this));
        vault=new CurveYieldXToken(cyd,"CurveYield Vault","wCYDx",address(this),address(this),0,1,2);
        home=new MegaFreezer(cyd,IERC4626(address(vault)),ENDPOINT,address(this));
        remote=new PermanentFreezer(cyd,IERC4626(address(vault)),false,ENDPOINT,ETH_EID,address(this));
        oracle=new ScalarOracleFixture();
        cyd.mint(address(this),10000 ether);
        cyd.approve(address(vault),type(uint256).max);
        vault.deposit(1000 ether,address(this));
        vault.setFeeRecipient(address(home));
    }
    function testLocalFrozenAndShareGrowth() public {
        cyd.transfer(address(home),100 ether);
        vault.transfer(address(home),100 ether);
        (uint256 direct,uint256 shares,uint256 backing)=home.localBalances();
        require(direct==100 ether && shares==100 ether && backing==100 ether);
        vault.setFees(125,125,3500);
        vault.transfer(HOLDER,100 ether);
        (direct,shares,backing)=home.localBalances();
        require(direct==100 ether && shares==100.125 ether && backing>shares);
        MegaFreezer.Stats memory s=home.getStats();
        require(s.knownFrozen==direct+backing && s.supplyAvailable && !s.priceAvailable);
        require(s.maximumSupply==1_000_000_000 ether && s.issuedSupply==10000 ether);
        require(s.effectiveSupply==s.issuedSupply-s.knownFrozen);
        require(address(home.cyd())==address(cyd) && address(home.vault())==address(vault));
        require(!home.countNativeCYD());
        vm.deal(address(this),1 ether);
        (bool ok,)=address(home).call{value:1 ether}("");
        require(ok);
        (direct,,)=home.localBalances();
        require(direct==100 ether);
        (ok,)=address(home).call(abi.encodeWithSignature("withdraw(address,uint256)",address(this),1 ether));
        require(!ok);
        require(cyd.allowance(address(home),address(this))==0 && vault.allowance(address(home),address(this))==0);
    }
    function testOracleAndMissingCoverage() public {
        home.setOracle(address(oracle),oracle.price_oracle.selector,6);
        (uint256 price,bool ok)=home.readPrice();
        require(ok && price==1.234567 ether);
        MegaFreezer.Stats memory s=home.getStats();
        require(s.priceAvailable && s.fdvUSD==1_234_567_000 ether && s.effectiveMarketValueUSD==12345.67 ether);
        home.setPeer(ETH_EID,bytes32(uint256(uint160(address(remote)))));
        s=home.getStats();
        require(!s.supplyAvailable && s.sourcesExpected==1 && s.sourcesReported==0 && s.priceAvailable);
        home.setOracle(address(oracle),oracle.negative.selector,18);
        (,ok)=home.readPrice(); require(!ok);
        home.setOracle(address(oracle),oracle.malformed.selector,18);
        (,ok)=home.readPrice(); require(!ok);
        home.setOracle(address(oracle),oracle.fail.selector,18);
        (,ok)=home.readPrice(); require(!ok);
        oracle.setQuote(0);
        home.setOracle(address(oracle),oracle.price_oracle.selector,18);
        (,ok)=home.readPrice(); require(!ok);
        vm.expectRevert(); vm.prank(HOLDER);
        home.setOracle(address(oracle),oracle.price_oracle.selector,6);
        home.setOracle(address(0),bytes4(0),0);
        s=home.getStats(); require(!s.priceAvailable && s.issuedSupply==10000 ether);
    }
    function _receive(bytes32 sender,uint64 nonce,uint256 direct,uint256 backing) private {
        vm.prank(ENDPOINT);
        home.lzReceive(Origin(ETH_EID,sender,nonce),bytes32(uint256(nonce)),
            abi.encode(direct,1 ether,backing,block.number,block.timestamp),address(0),"");
    }
    function testAuthenticatedSnapshotReplacement() public {
        bytes32 peer=bytes32(uint256(uint160(address(remote))));
        home.setPeer(ETH_EID,peer);
        require(home.sourceCount()==1 && home.sourceEids(0)==ETH_EID && home.peers(ETH_EID)==peer);
        Origin memory origin=Origin(ETH_EID,peer,1);
        bytes memory message=abi.encode(100 ether,1 ether,20 ether,block.number,block.timestamp);
        vm.expectRevert();
        home.lzReceive(origin,bytes32(uint256(1)),message,address(0),"");
        vm.expectRevert();
        _receive(bytes32(uint256(99)),1,100 ether,20 ether);
        _receive(peer,2,100 ether,20 ether);
        MegaFreezer.Stats memory s=home.getStats();
        require(s.supplyAvailable && s.knownFrozen==120 ether);
        _receive(peer,3,101 ether,25 ether);
        s=home.getStats(); require(s.knownFrozen==126 ether);
        vm.expectRevert(); _receive(peer,2,100 ether,20 ether);
        _receive(peer,4,20000 ether,0);
        s=home.getStats(); require(!s.supplyAvailable);
        home.setPeer(ETH_EID,bytes32(uint256(123)));
        s=home.getStats(); require(!s.supplyAvailable && s.sourcesReported==0);
        require(home.allowInitializePath(Origin(ETH_EID,bytes32(uint256(123)),1)));
        require(home.nextNonce(ETH_EID,peer)==0);
        require(home.isComposeMsgSender(origin,"",address(home)));
        (,uint64 version)=home.oAppVersion(); require(version==2);
        home.setDelegate(address(this));
    }
    function testNativeCustodyAndEndpointQuoteSend() public {
        FreezerCustody nativeSink=new FreezerCustody(cyd,IERC4626(address(0)),true);
        vm.deal(address(nativeSink),2 ether);
        cyd.transfer(address(nativeSink),3 ether);
        (uint256 direct,uint256 shares,uint256 backing)=nativeSink.localBalances();
        require(direct==5 ether && shares==0 && backing==0);
        require(remote.homeEid()==ETH_EID && address(remote.endpoint())==ENDPOINT);
        remote.setPeer(ETH_EID,bytes32(uint256(uint160(address(home)))));
        cyd.transfer(address(remote),30 ether);
        vault.transfer(address(remote),10 ether);
        // Type 3, executor worker 1, option size 17, lzReceive option 1, 200k gas.
        bytes memory options=abi.encodePacked(uint16(3),uint8(1),uint16(17),uint8(1),uint128(200000));
        MessagingFee memory fee=remote.quoteSnapshot(options);
        require(fee.nativeFee>0 && fee.lzTokenFee==0);
        vm.deal(address(this),fee.nativeFee);
        MessagingReceipt memory receipt=remote.sendSnapshot{value:fee.nativeFee}(options);
        require(receipt.nonce>0 && receipt.guid!=bytes32(0));
        (direct,shares,backing)=remote.localBalances();
        require(direct==30 ether && shares==10 ether && backing==10 ether);
        (uint64 version,)=remote.oAppVersion(); require(version==1);
    }
    function testNativeFeeSettlement() public {
        vm.expectRevert();
        new NativeFeeFreezerSettlement(address(0));
        NativeFeeFreezerSettlement transit = new NativeFeeFreezerSettlement(address(home));
        vm.etch(address(100),type(ArbSysWithdrawalFixture).runtimeCode);
        ArbSysWithdrawalFixture arb = ArbSysWithdrawalFixture(address(100));
        require(transit.parentFreezer()==address(home));
        vm.deal(address(this),3 ether);
        (bool ok,) = address(transit).call{value:1 ether}("");
        require(ok);
        vm.deal(address(transit),3 ether); // Model native execution fee balance credits.
        arb.setReject(true);
        vm.expectRevert();
        transit.settle();
        require(address(transit).balance==3 ether && arb.count()==0);
        arb.setReject(false);
        vm.prank(HOLDER);
        require(transit.settle()==0);
        require(address(transit).balance==0 && arb.destination()==address(home) && arb.amount()==3 ether);
        require(cyd.balanceOf(address(home))==0); // Pending withdrawal is not frozen parent supply.
        vm.expectRevert();
        transit.settle();
        vm.deal(address(transit),0.01 ether);
        vm.prank(address(0xB0B));
        require(transit.settle()==1 && arb.amount()==0.01 ether && arb.destination()==address(home));
        require(address(transit).balance==0);
    }
}


/// @dev Fork EVM lacks ArbOS. Model only the native withdrawal call boundary.
/// This deliberately does not represent successful parent outbox execution.
contract NativeFeeArbSysFixture {
    address public destination;
    uint256 public value;
    uint256 public count;
    bool public fail;

    function setFail(bool v) external { fail=v; }

    function withdrawEth(address to) external payable returns (uint256) {
        require(!fail);
        destination=to;
        value=msg.value;
        return ++count;
    }
}

contract NativeFeeFreezerSettlementQualificationV1 {
    VmFreezer private constant vm=VmFreezer(address(uint160(uint256(keccak256("hevm cheat code")))));

    function testSettlement() public {
        require(block.chainid==42161);
        // Isolate the missing precompile behavior from the production contract.
        vm.etch(address(100),type(NativeFeeArbSysFixture).runtimeCode);
        NativeFeeArbSysFixture arb=NativeFeeArbSysFixture(address(100));
        NativeFeeFreezerSettlement sink=new NativeFeeFreezerSettlement(address(0xBEEF));
        require(sink.parentFreezer()==address(0xBEEF));
        // Simulate direct balance credits by ArbOS.
        vm.deal(address(sink),35 ether);
        vm.prank(address(0xCAFE));
        require(sink.settle()==1);
        require(address(sink).balance==0 && arb.destination()==address(0xBEEF) && arb.value()==35 ether);
        vm.expectRevert(); sink.settle();
        vm.deal(address(this),2 ether);
        (bool ok,)=address(sink).call{value:2 ether}("");
        require(ok);
        arb.setFail(true);
        vm.expectRevert(); sink.settle();
        require(address(sink).balance==2 ether && arb.count()==1);
        arb.setFail(false);
        vm.prank(address(0xCAFE));
        require(sink.settle()==2);
        require(address(sink).balance==0 && arb.destination()==address(0xBEEF) && arb.value()==2 ether);
        vm.expectRevert(); new NativeFeeFreezerSettlement(address(0));
    }
}
