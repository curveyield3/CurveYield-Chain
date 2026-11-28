// SPDX-License-Identifier: MIT
pragma solidity ^0.8.17;

import "./SequencerInbox.t.sol";
import {OwnerAdjustableExchangeRatePricer} from "./fee-token-pricers/OwnerAdjustableExchangeRatePricer.sol";

/// Only ArbOS precompile calls are modeled; all pricer, inbox and bridge code is real.
contract CYDPricerArbSysFixture {
    function arbOSVersion() external pure returns (uint256) { return 11; }
    function arbBlockNumber() external view returns (uint256) { return block.number; }
}

contract CYDPricerGasInfoFixture {
    function getCurrentTxL1GasFees() external pure returns (uint256) { return 30_000_000_000; }
}

contract CYDFeePricerQualificationV3 is SequencerInboxTest {
    function testCYDPricerUnitRate() public { _qualifyRate(1e18); }
    function testCYDPricerHigherRate() public { _qualifyRate(100e18); }
    function testCYDPricerFractionalRate() public { _qualifyRate(333333333333333333); }

    function _deployProductionPricer() private returns (OwnerAdjustableExchangeRatePricer) {
        bytes memory creation = abi.encodePacked(
            vm.getCode("test/foundry/fixtures/ProductionCYDPricer.json"), abi.encode(uint256(1e18))
        );
        address deployed;
        assembly { deployed := create(0, add(creation, 32), mload(creation)) }
        require(deployed != address(0) && deployed.code.length == 863, "wrong production pricer");
        return OwnerAdjustableExchangeRatePricer(deployed);
    }

    function _qualifyRate(uint256 rate) private {
        require(block.chainid == 42161, "wrong parent");
        vm.etch(address(100), type(CYDPricerArbSysFixture).runtimeCode);
        vm.etch(address(0x6c), type(CYDPricerGasInfoFixture).runtimeCode);
        (SequencerInbox inbox, ERC20Bridge bridge) = deployFeeTokenBasedRollup();
        OwnerAdjustableExchangeRatePricer pricer = _deployProductionPricer();
        assertEq(pricer.owner(), address(this));
        assertEq(pricer.getExchangeRate(), 1e18);
        assertEq(pricer.exchangeRate(), 1e18);
        vm.prank(address(0xBAD));
        vm.expectRevert();
        pricer.setExchangeRate(rate);
        assertEq(pricer.getExchangeRate(), 1e18);
        pricer.setExchangeRate(rate);
        assertEq(pricer.exchangeRate(), rate);
        assertEq(pricer.getExchangeRate(), rate);
        vm.prank(address(0xBAD));
        vm.expectRevert();
        inbox.setFeeTokenPricer(IFeeTokenPricer(address(pricer)));
        vm.prank(rollupOwner);
        inbox.setFeeTokenPricer(IFeeTokenPricer(address(pricer)));
        assertEq(address(inbox.feeTokenPricer()), address(pricer));

        bytes memory data = hex"80567890";
        bytes32 messageDataHash = RAND.Bytes32();
        vm.prank(dummyInbox);
        bridge.enqueueDelayedMessage(3, address(140), messageDataHash, 0);
        uint256 subCount = bridge.sequencerReportedSubMessageCount();
        uint256 sequence = bridge.sequencerMessageCount();
        uint256 delayed = bridge.delayedMessageCount();
        // Pinned upstream fixture checks the exact spending report payload and
        // its delayed-inbox accumulator, including parent-data reimbursement.
        expectEvents(IBridge(address(bridge)), inbox, data, true, true, rate);
        vm.prank(tx.origin);
        inbox.addSequencerL2BatchFromOrigin(
            sequence, data, delayed, IGasRefunder(address(0)), subCount, subCount + 1
        );
        assertEq(bridge.sequencerMessageCount(), sequence + 1);
        assertEq(bridge.delayedMessageCount(), delayed + 1);
    }
}
