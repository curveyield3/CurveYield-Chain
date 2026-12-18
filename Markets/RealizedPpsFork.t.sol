// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {CurveYieldRealizedPpsIRM, PpsMarketParams, PpsMarket} from "./CurveYieldRealizedPpsIRM.sol";

interface VmPps { function warp(uint256) external; function getBlockTimestamp() external view returns (uint256); function prank(address) external; }
interface MorphoPps {
    function owner() external view returns(address);
    function enableIrm(address) external;
    function createMarket(PpsMarketParams calldata) external;
    function market(bytes32) external view returns(PpsMarket memory);
    function supply(PpsMarketParams calldata,uint256,uint256,address,bytes calldata) external returns(uint256,uint256);
    function borrow(PpsMarketParams calldata,uint256,uint256,address,address) external returns(uint256,uint256);
    function repay(PpsMarketParams calldata,uint256,uint256,address,bytes calldata) external returns(uint256,uint256);
    function supplyCollateral(PpsMarketParams calldata,uint256,address,bytes calldata) external;
    function withdrawCollateral(PpsMarketParams calldata,uint256,address,address) external;
    function accrueInterest(PpsMarketParams calldata) external;
    function position(bytes32,address) external view returns(uint256,uint128,uint128);
    function withdraw(PpsMarketParams calldata,uint256,uint256,address,address) external returns(uint256,uint256);
}
contract PpsTestToken {
    mapping(address=>uint256) public balanceOf;
    mapping(address=>mapping(address=>uint256)) public allowance;
    uint256 public pps = 1e18;
    bool public unavailable;
    function setPps(uint256 p) external { pps=p; }
    function setUnavailable(bool p) external { unavailable=p; }
    function getPricePerFullShare() external view returns(uint256){ require(!unavailable); return pps; }
    function convertToAssets(uint256 s) external view returns(uint256){ require(!unavailable); return s*pps/1e18; }
    function mint(address a,uint256 v) external { balanceOf[a]+=v; }
    function approve(address r,uint256 v) external returns(bool){ allowance[msg.sender][r]=v; return true; }
    function transfer(address r,uint256 v) external returns(bool){ balanceOf[msg.sender]-=v; balanceOf[r]+=v; return true; }
    function transferFrom(address a,address r,uint256 v) external returns(bool){
        if(allowance[a][msg.sender]!=type(uint256).max) allowance[a][msg.sender]-=v;
        balanceOf[a]-=v; balanceOf[r]+=v; return true;
    }
}
contract PpsTestOracle { function price() external pure returns(uint256){ return 1e36; } }
contract RealizedPpsForkTest {
    VmPps constant vm=VmPps(address(uint160(uint256(keccak256("hevm cheat code")))));
    MorphoPps constant M=MorphoPps(address(bytes20(hex"cce2862aed7f2248063c3dcf6906582166c2b6ca")));
    address constant LIVE=address(bytes20(hex"876a56e39e51b4b9734d9798c33bfb186d15d766"));
    address constant NEW=address(0x1234);
    PpsTestToken loan;
    PpsTestToken coll;
    CurveYieldRealizedPpsIRM irm;
    PpsMarketParams p;
    bytes32 id;
    event Snapshot(bytes32 stage,uint256 debt,uint256 supply,uint256 pps,uint256 loanWallet,uint256 collateralWallet,uint256 loanMorpho,uint256 collMorpho,uint256 supplyShares,uint256 debtShares,uint256 collateralShares);
    function _snap(bytes32 stage) internal {
        PpsMarket memory m=M.market(id);
        (uint256 a,uint128 b,uint128 c)=M.position(id,address(this));
        emit Snapshot(stage,m.totalBorrowAssets,m.totalSupplyAssets,irm.highWaterPps(id),loan.balanceOf(address(this)),coll.balanceOf(address(this)),loan.balanceOf(address(M)),coll.balanceOf(address(M)),a,b,c);
    }
    function _init(address token,uint256 size,uint256 low,uint256 mid,uint256 high) internal {
        irm=new CurveYieldRealizedPpsIRM(address(M),token,size,low,mid,high,0.5e18,0,3.65e18);
        vm.prank(M.owner()); M.enableIrm(address(irm));
        p=PpsMarketParams(address(loan),token,address(new PpsTestOracle()),address(irm),0.81e18);
        id=keccak256(abi.encode(p)); M.createMarket(p);
    }
    function setUp() external {
        assert(block.chainid==252 && address(M).code.length>0);
        loan=new PpsTestToken(); coll=new PpsTestToken();
        _init(address(coll),1e18,0,0.5e18,1e18);
        loan.mint(address(this),3000e18);
        coll.mint(address(this),2000e18);
        loan.approve(address(M),type(uint256).max);
        coll.approve(address(M),type(uint256).max);
        _snap("pre supply"); M.supply(p,1200e18,0,address(this),""); _snap("post supply");
        _snap("pre collateral"); M.supplyCollateral(p,1000e18,address(this),""); _snap("post collateral");
    }
    function _advance(uint256 next) internal { vm.warp(vm.getBlockTimestamp()+7 days); coll.setPps(next); }
    function _debt() internal view returns(uint256){ return M.market(id).totalBorrowAssets; }
    function _borrow(uint256 a) internal { _snap("pre borrow"); M.borrow(p,a,0,address(this),address(this)); _snap("post borrow"); }
    function _accrue(bytes32 label) internal {
        _snap("pre accrue");
        PpsMarket memory m=M.market(id);
        uint256 rate=irm.borrowRateView(p,m);
        uint256 x=rate*(vm.getBlockTimestamp()-m.lastUpdate);
        uint256 y=x*x/2e18;
        uint256 expected=uint256(m.totalBorrowAssets)+(uint256(m.totalBorrowAssets)*(x+y+y*x/3e18))/1e18;
        M.accrueInterest(p);
        _snap(label);
        assert(_debt()==expected);
    }
    function testOnePercentAtHalfUtilizationAndFullExit() external {
        _borrow(600e18);
        _advance(1.01e18); _accrue("after 1 pct at half");
        assert(_debt()>602.999e18 && _debt()<=603e18);
        _advance(1.01e18); uint256 debt=_debt(); _accrue("flat"); assert(_debt()==debt);
        (,uint128 shares,)=M.position(id,address(this));
        _snap("pre repay all"); M.repay(p,0,shares,address(this),""); _snap("post repay all");
        _snap("pre reverse coll"); M.withdrawCollateral(p,1000e18,address(this),address(this)); _snap("post reverse coll");
        (uint256 supply,,)=M.position(id,address(this));
        _snap("pre redeem"); M.withdraw(p,0,supply,address(this),address(this)); _snap("post redeem");
        (uint256 sr,uint128 br,uint128 cr)=M.position(id,address(this));
        assert(sr==0 && br==0 && cr==0 && _debt()==0 && coll.balanceOf(address(this))==2000e18);
    }
    function testLossRecoveryAndUnavailableQuote() external {
        _borrow(600e18);
        _advance(0.99e18); _accrue("loss"); assert(_debt()==600e18);
        _advance(1e18); _accrue("recovery"); assert(_debt()==600e18);
        _advance(1.01e18); coll.setUnavailable(true);
        _accrue("reader offline"); assert(_debt()==600e18 && irm.highWaterPps(id)==1e18);
        vm.warp(vm.getBlockTimestamp()+7 days); coll.setUnavailable(false);
        _accrue("reader restored"); assert(_debt()>602.999e18 && _debt()<=603e18);
    }
    function testBorrowBeginsAfterVisibleGrowth() external {
        _advance(1.05e18);
        _borrow(600e18); assert(_debt()==600e18 && irm.highWaterPps(id)==1.05e18);
        _advance(1.06e18); _accrue("new loan delta");
        assert(_debt()>602.85e18 && _debt()<602.86e18);
    }
    function testSameTimestampDoesNotReaccrue() external {
        _borrow(600e18); coll.setPps(1.01e18);
        _accrue("same time"); assert(_debt()==600e18 && irm.highWaterPps(id)==1e18);
        vm.warp(vm.getBlockTimestamp()+1); _accrue("next timestamp");
        assert(_debt()>600e18 && _debt()<600.001e18);
    }
    function testNonlinearKinkAtHalfAndMarketIsolation() external {
        bytes32 initial=id;
        _init(address(coll),1e18,0.1e18,0.3e18,0.8e18);
        M.supply(p,1200e18,0,address(this),""); M.supplyCollateral(p,1000e18,address(this),"");
        _borrow(600e18); _advance(1.01e18); _accrue("at configured kink");
        assert(_debt()>601.799e18 && _debt()<=601.8e18);
        assert(M.market(initial).totalBorrowAssets==0);
    }
    function testTenToTwoHundredPercentAtFullUtilization() external {
        _snap("pre free collateral"); M.withdrawCollateral(p,1000e18,address(this),address(this)); _snap("post free collateral");
        _init(address(coll),1e18,0.1e18,0.7e18,2e18);
        assert(irm.minYieldShare()==0.1e18 && irm.kinkYieldShare()==0.7e18 &&
            irm.kinkUtilization()==0.5e18 && irm.maxYieldShare()==2e18);
        _snap("pre 200 pct supply"); M.supply(p,1200e18,0,address(this),""); _snap("post 200 pct supply");
        _snap("pre 200 pct coll"); M.supplyCollateral(p,1600e18,address(this),""); _snap("post 200 pct coll");
        _borrow(1200e18);
        _advance(1.01e18); _accrue("200 pct at full utilization");
        assert(_debt()>1223.998e18 && _debt()<=1224e18);
    }
    function testTwentyToFiftyPercentNonDefaultKink() external {
        irm=new CurveYieldRealizedPpsIRM(address(M),address(coll),1e18,0.2e18,0.35e18,0.5e18,0.6e18,0,3.65e18);
        vm.prank(M.owner()); M.enableIrm(address(irm));
        p=PpsMarketParams(address(loan),address(coll),address(new PpsTestOracle()),address(irm),0.81e18);
        id=keccak256(abi.encode(p)); M.createMarket(p);
        assert(irm.minYieldShare()==0.2e18 && irm.kinkYieldShare()==0.35e18 &&
            irm.kinkUtilization()==0.6e18 && irm.maxYieldShare()==0.5e18);
        _snap("pre 60 pct supply"); M.supply(p,1200e18,0,address(this),""); _snap("post 60 pct supply");
        _snap("pre 60 pct coll"); M.supplyCollateral(p,1000e18,address(this),""); _snap("post 60 pct coll");
        _borrow(720e18);
        _advance(1.01e18); _accrue("35 pct share at 60 pct kink");
        assert(_debt()>722.519e18 && _debt()<=722.52e18);
    }
    function testThreeHundredPercentIsHardConfigurationLimit() external {
        _init(address(coll),1e18,0.1e18,0.7e18,3e18);
        assert(irm.maxYieldShare()==3e18);
        try new CurveYieldRealizedPpsIRM(address(M),address(coll),1e18,0.1e18,0.7e18,3e18+1,0.5e18,0,3.65e18)
            returns (CurveYieldRealizedPpsIRM) { revert("accepted above 300%"); }
        catch (bytes memory reason) { assert(bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidParameter.selector); }
    }
    function testLiveCollateralNativeSelector() external {
        _init(LIVE,0,0,0.5e18,1e18);
        assert(irm.highWaterPps(id)>0 && irm.MORPHO()==address(M) && irm.collateral()==LIVE);
        vm.warp(vm.getBlockTimestamp()+30);
        M.accrueInterest(p); assert(_debt()==0);
    }
    function testAprFloorAndCeiling() external {
        irm=new CurveYieldRealizedPpsIRM(address(M),address(coll),1e18,0,0.5e18,1e18,0.5e18,0.05e18,0.08e18);
        vm.prank(M.owner()); M.enableIrm(address(irm));
        p=PpsMarketParams(address(loan),address(coll),address(new PpsTestOracle()),address(irm),0.81e18);
        id=keccak256(abi.encode(p)); M.createMarket(p);
        _snap("pre supply bounds"); M.supply(p,1200e18,0,address(this),""); _snap("post supply bounds");
        _snap("pre coll bounds"); M.supplyCollateral(p,1000e18,address(this),""); _snap("post coll bounds");
        _borrow(600e18);
        _advance(0.99e18);
        assert(irm.borrowRateView(p,M.market(id))==uint256(0.05e18)/365 days);
        _accrue("minimum APR at loss");
        _advance(1.1e18);
        assert(irm.borrowRateView(p,M.market(id))==uint256(0.08e18)/365 days);
        _accrue("maximum APR at jump");
        assert(irm.highWaterPps(id)==1.1e18);
        _advance(1.1e18);
        assert(irm.borrowRateView(p,M.market(id))==uint256(0.05e18)/365 days);
        _accrue("no cap carryover");
    }
    event LateBorrowerState(bytes32 stage,uint256 quote,uint256 walletLoan,uint256 walletCollateral,uint128 debtShares,uint128 collateralShares,uint256 marketDebt);
    function _late(bytes32 stage) internal {
        (,uint128 b,uint128 c)=M.position(id,NEW);
        PpsMarket memory market=M.market(id);
        emit LateBorrowerState(stage,irm.borrowRateView(p,market),loan.balanceOf(NEW),coll.balanceOf(NEW),b,c,market.totalBorrowAssets);
    }
    function testOnlyPastGrowthAndLateBorrowerPaysNoOldYield() external {
        _borrow(600e18);
        _advance(1e18);
        _accrue("no growth before harvest");
        assert(_debt()==600e18);
        _advance(1.01e18);
        coll.mint(NEW,500e18);
        vm.prank(NEW); coll.approve(address(M),type(uint256).max);
        _late("pre late collateral");
        vm.prank(NEW); M.supplyCollateral(p,500e18,NEW,"");
        _late("post late collateral");
        _snap("before late borrower"); _late("before late borrower");
        vm.prank(NEW); M.borrow(p,300e18,0,NEW,NEW);
        _snap("after late borrower"); _late("after late borrower");
        assert(_debt()==902999993749788723600);
        assert(loan.balanceOf(NEW)==300e18);
        uint256 total=_debt();
        _advance(1.01e18); _accrue("one flat week");
        _advance(1.01e18); _accrue("two flat weeks");
        assert(_debt()==total);
        (,uint128 newShares,)=M.position(id,NEW);
        loan.mint(NEW,2);
        vm.prank(NEW); loan.approve(address(M),type(uint256).max);
        _snap("pre late repayment"); _late("pre late repayment");
        vm.prank(NEW); (uint256 paid,)=M.repay(p,0,newShares,NEW,"");
        _snap("post late repayment"); _late("post late repayment");
        assert(paid>=300e18 && paid<=300e18+2 && _debt()==total-paid);
        _late("pre late withdrawal");
        vm.prank(NEW); M.withdrawCollateral(p,500e18,NEW,NEW);
        _late("post late withdrawal"); assert(coll.balanceOf(NEW)==500e18);
        (,uint128 oldShares,)=M.position(id,address(this));
        _snap("pre old repayment"); M.repay(p,0,oldShares,address(this),""); _snap("post old repayment");
        _snap("pre collateral exit"); M.withdrawCollateral(p,1000e18,address(this),address(this)); _snap("post collateral exit");
        (uint256 lenderShares,,)=M.position(id,address(this));
        _snap("pre lender exit"); M.withdraw(p,0,lenderShares,address(this),address(this)); _snap("post lender exit");
        (uint256 a,uint128 b,uint128 c)=M.position(id,address(this));
        assert(a==0 && b==0 && c==0 && _debt()==0);
    }
    function testWrongCallerLeavesStateUnchanged() external {
        bytes32 initial=id;
        (bool ok,bytes memory reason)=address(irm).call(abi.encodeCall(irm.borrowRate,(p,M.market(id))));
        assert(!ok && bytes4(reason)==CurveYieldRealizedPpsIRM.NotMorpho.selector && irm.highWaterPps(initial)==1e18);
    }
}
