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
    bool public shortResult;
    function setPps(uint256 p) external { pps=p; }
    function setUnavailable(bool p) external { unavailable=p; }
    function setShortResult(bool p) external { shortResult=p; }
    function getPricePerFullShare() external view returns(uint256){ require(!unavailable); return pps; }
    function convertToAssets(uint256 s) external view returns(uint256){ require(!unavailable); if(shortResult) assembly { mstore(0,1) return(1,31) } return s*pps/1e18; }
    function mint(address a,uint256 v) external { balanceOf[a]+=v; }
    function approve(address r,uint256 v) external returns(bool){ allowance[msg.sender][r]=v; return true; }
    function transfer(address r,uint256 v) external returns(bool){ balanceOf[msg.sender]-=v; balanceOf[r]+=v; return true; }
    function transferFrom(address a,address r,uint256 v) external returns(bool){
        if(allowance[a][msg.sender]!=type(uint256).max) allowance[a][msg.sender]-=v;
        balanceOf[a]-=v; balanceOf[r]+=v; return true;
    }
}
contract PpsTestOracle { function price() external pure returns(uint256){ return 1e36; } }
contract SeparatePpsFeed {
    uint256 public currentSharePrice;
    constructor(uint256 quote) { currentSharePrice=quote; }
    function setQuote(uint256 quote) external { currentSharePrice=quote; }
    function sampleShares(uint256 shares) external view returns(uint256) { return currentSharePrice*shares; }
}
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
        bytes4 selector = size == 0 ? bytes4(keccak256("getPricePerFullShare()")) : PpsTestToken.convertToAssets.selector;
        _initFeed(token,token,selector,size,low,mid,high,3.65e18);
    }
    function _initFeed(address token,address source,bytes4 selector,uint256 size,uint256 low,uint256 mid,uint256 high,uint256 cap) internal {
        irm=new CurveYieldRealizedPpsIRM(address(M),token,source,selector,size,low,mid,high,0.5e18,0,cap);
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
        irm=new CurveYieldRealizedPpsIRM(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,0.2e18,0.35e18,0.5e18,0.6e18,0,3.65e18);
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
        try new CurveYieldRealizedPpsIRM(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,0.1e18,0.7e18,3e18+1,0.5e18,0,3.65e18)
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
        irm=new CurveYieldRealizedPpsIRM(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,0,0.5e18,1e18,0.5e18,0.05e18,0.08e18);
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

    event ExpectedMatrix(uint256 profile,uint256 utilization,uint256 pps,uint256 expectedRate,uint256 expectedInterest);
    function _openNew(uint256[6] memory cfg) internal {
        _snap("pre free base collateral");
        M.withdrawCollateral(p,1000e18,address(this),address(this));
        _snap("post free base collateral");
        irm=new CurveYieldRealizedPpsIRM(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,cfg[0],cfg[1],cfg[2],cfg[3],cfg[4],cfg[5]);
        vm.prank(M.owner()); M.enableIrm(address(irm));
        p=PpsMarketParams(address(loan),address(coll),address(new PpsTestOracle()),address(irm),0.81e18);
        id=keccak256(abi.encode(p)); M.createMarket(p);
        _snap("pre funding"); M.supply(p,1200e18,0,address(this),""); _snap("post funding");
        _snap("pre collateral"); M.supplyCollateral(p,1600e18,address(this),""); _snap("post collateral");
    }
    function _exitNew() internal {
        (,uint128 b,)=M.position(id,address(this));
        _snap("before repay all"); M.repay(p,0,b,address(this),""); _snap("after repay all");
        _snap("before withdraw collateral");
        M.withdrawCollateral(p,1600e18,address(this),address(this));
        _snap("after withdraw collateral");
        (uint256 l,,)=M.position(id,address(this));
        _snap("before lender exit"); M.withdraw(p,0,l,address(this),address(this)); _snap("after lender exit");
        (uint256 a,uint128 x,uint128 y)=M.position(id,address(this));
        assert(a==0 && x==0 && y==0 && _debt()==0 && coll.balanceOf(address(this))==2000e18);
    }
    // Expected constants are derived off-chain from the configured piecewise curve,
    // integer rounding, and Morpho's interest formula, not the IRM's own preview.
    function _matrix(uint256 profile,uint256 utilization,uint256 ppsPct,uint256 wantedRate,uint256 wantedInterest) internal {
        if (profile==0) _openNew([uint256(0),0.5e18,1e18,0.5e18,0,3.65e18]);
        else if (profile==1) _openNew([uint256(0.2e18),0.35e18,0.5e18,0.6e18,0,3.65e18]);
        else _openNew([uint256(0.1e18),0.7e18,3e18,0.5e18,0,3.65e18]);
        uint256 principal=12e18*utilization;
        _borrow(principal);
        _advance(ppsPct*1e16);
        emit ExpectedMatrix(profile,utilization,ppsPct,wantedRate,wantedInterest);
        assert(irm.borrowRateView(p,M.market(id))==wantedRate);
        _accrue("matrix accrued");
        assert(_debt()==principal+wantedInterest);
        _exitNew();
    }
    function testMatrixP0U10Pps98() external { _matrix(0,10,98,0,0); }
    function testMatrixP0U10Pps100() external { _matrix(0,10,100,0,0); }
    function testMatrixP0U10Pps101() external { _matrix(0,10,101,1652612847,119999989998870720); }
    function testMatrixP0U10Pps110() external { _matrix(0,10,110,16452130879,1199990000667408600); }
    function testMatrixP0U44Pps98() external { _matrix(0,44,98,0,0); }
    function testMatrixP0U44Pps100() external { _matrix(0,44,100,0,0); }
    function testMatrixP0U44Pps101() external { _matrix(0,44,101,7259162118,2323196251806830928); }
    function testMatrixP0U44Pps110() external { _matrix(0,44,110,71185247310,23228257039514638848); }
    function testMatrixP0U68Pps98() external { _matrix(0,68,98,0,0); }
    function testMatrixP0U68Pps100() external { _matrix(0,68,100,0,0); }
    function testMatrixP0U68Pps101() external { _matrix(0,68,101,11205288263,5548778619214208448); }
    function testMatrixP0U68Pps110() external { _matrix(0,68,110,108736810864,55466686457754873504); }
    function testMatrixP0U100Pps98() external { _matrix(0,100,98,0,0); }
    function testMatrixP0U100Pps100() external { _matrix(0,100,100,0,0); }
    function testMatrixP0U100Pps101() external { _matrix(0,100,101,16452130879,11999900006674086000); }
    function testMatrixP0U100Pps110() external { _matrix(0,100,110,115740740740,87008599999423450800); }
    function testMatrixP1U10Pps98() external { _matrix(1,10,98,0,0); }
    function testMatrixP1U10Pps100() external { _matrix(1,10,100,0,0); }
    function testMatrixP1U10Pps101() external { _matrix(1,10,101,3716057530,269999886056628360); }
    function testMatrixP1U10Pps110() external { _matrix(1,10,110,36788510212,2699886135691804920); }
    function testMatrixP1U44Pps98() external { _matrix(1,44,98,0,0); }
    function testMatrixP1U44Pps100() external { _matrix(1,44,100,0,0); }
    function testMatrixP1U44Pps101() external { _matrix(1,44,101,5117728895,1636798688925837888); }
    function testMatrixP1U44Pps110() external { _matrix(1,44,110,50474262684,16366690102491175392); }
    function testMatrixP1U68Pps98() external { _matrix(1,68,98,0,0); }
    function testMatrixP1U68Pps100() external { _matrix(1,68,100,0,0); }
    function testMatrixP1U68Pps101() external { _matrix(1,68,101,6271153591,3100796268622627392); }
    function testMatrixP1U68Pps110() external { _matrix(1,68,110,61659163720,31004272547324200176); }
    function testMatrixP1U100Pps98() external { _matrix(1,100,98,0,0); }
    function testMatrixP1U100Pps100() external { _matrix(1,100,100,0,0); }
    function testMatrixP1U100Pps101() external { _matrix(1,100,101,8246579318,5999987499577447200); }
    function testMatrixP1U100Pps110() external { _matrix(1,100,110,80655568460,59987521945075512000); }
    function testMatrixP2U10Pps98() external { _matrix(2,10,98,0,0); }
    function testMatrixP2U10Pps100() external { _matrix(2,10,100,0,0); }
    function testMatrixP2U10Pps101() external { _matrix(2,10,101,3633569211,263999893488849960); }
    function testMatrixP2U10Pps110() external { _matrix(2,10,110,35979882666,2639893557516815280); }
    function testMatrixP2U44Pps98() external { _matrix(2,44,98,0,0); }
    function testMatrixP2U44Pps100() external { _matrix(2,44,100,0,0); }
    function testMatrixP2U44Pps101() external { _matrix(2,44,101,10351095443,3315829102410467280); }
    function testMatrixP2U44Pps110() external { _matrix(2,44,110,100674790416,33147532067084676384); }
    function testMatrixP2U68Pps98() external { _matrix(2,68,98,0,0); }
    function testMatrixP2U68Pps100() external { _matrix(2,68,100,0,0); }
    function testMatrixP2U68Pps101() external { _matrix(2,68,101,25072992601,12468237448191188160); }
    function testMatrixP2U68Pps110() external { _matrix(2,68,110,115740740740,59165847999607946544); }
    function testMatrixP2U100Pps98() external { _matrix(2,100,98,0,0); }
    function testMatrixP2U100Pps100() external { _matrix(2,100,100,0,0); }
    function testMatrixP2U100Pps101() external { _matrix(2,100,101,48870122761,35997301751042725200); }
    function testMatrixP2U100Pps110() external { _matrix(2,100,110,115740740740,87008599999423450800); }

    function _denyConstructor(address caller,address asset,uint256 sample,uint256[6] memory c) internal {
        try new CurveYieldRealizedPpsIRM(caller,asset,address(coll),PpsTestToken.convertToAssets.selector,sample,c[0],c[1],c[2],c[3],c[4],c[5])
            returns(CurveYieldRealizedPpsIRM) { revert("bad constructor accepted"); }
        catch(bytes memory reason) { assert(bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidParameter.selector); }
    }
    function testRejectMissingMorphoCode() external { _denyConstructor(NEW,address(coll),1e18,[uint256(0),0.5e18,1e18,0.5e18,0,3.65e18]); }
    function testRejectMissingCollateralCode() external { _denyConstructor(address(M),NEW,1e18,[uint256(0),0.5e18,1e18,0.5e18,0,3.65e18]); }
    function testRejectKinkBelowMin() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0.6e18),0.5e18,1e18,0.5e18,0,3.65e18]); }
    function testRejectKinkAboveMax() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),1.1e18,1e18,0.5e18,0,3.65e18]); }
    function testRejectZeroKinkUtilization() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,0,0,3.65e18]); }
    function testRejectFullKinkUtilization() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,1e18,0,3.65e18]); }
    function testRejectAprAbove1000() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,0.5e18,0,10e18+1]); }
    function testRejectFloorAboveCeiling() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,0.5e18,0.08e18,0.07e18]); }
    function testRejectZeroAprCeiling() external { _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,0.5e18,0,0]); }
    function testRejectUnreadableInitialPps() external {
        coll.setUnavailable(true);
        _denyConstructor(address(M),address(coll),address(coll),PpsTestToken.convertToAssets.selector,1e18,[uint256(0),0.5e18,1e18,0.5e18,0,3.65e18]);
    }
    function testRejectWrongCollateralMarket() external {
        PpsMarketParams memory wrong=p;
        wrong.collateralToken=address(loan);
        bytes32 key=keccak256(abi.encode(wrong));
        (bool ok,bytes memory reason)=address(M).call(abi.encodeCall(M.createMarket,(wrong)));
        assert(!ok && bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidMarket.selector);
        assert(M.market(key).lastUpdate==0 && irm.highWaterPps(key)==0 && _debt()==0);
    }
    function testZeroAndOversizedLivePpsLeaveDebtAndWatermarkUnchanged() external {
        _borrow(600e18);
        _advance(0); _accrue("invalid zero");
        _advance(uint256(type(uint128).max)+1); _accrue("invalid oversized");
        assert(_debt()==600e18 && irm.highWaterPps(id)==1e18);
        _advance(1.01e18); _accrue("restored positive PPS");
        assert(_debt()==602999993749788723600);
    }
    function testExtremePpsJumpClipsAndCannotCarryIntoFlatTime() external {
        _borrow(600e18);
        vm.warp(vm.getBlockTimestamp()+1 days); coll.setPps(type(uint128).max);
        assert(irm.borrowRateView(p,M.market(id))==uint256(3.65e18)/365 days);
        _accrue("extreme PPS ceiling");
        uint256 accrued=_debt();
        assert(accrued>606e18 && accrued<607e18);
        vm.warp(vm.getBlockTimestamp()+730 days);
        _accrue("long flat after spike"); assert(_debt()==accrued);
    }
    function testConfiguredFloorAppliesWhenQuoteUnavailable() external {
        _openNew([uint256(0),0.5e18,1e18,0.5e18,0.05e18,0.08e18]);
        _borrow(600e18);
        _advance(1.01e18); coll.setUnavailable(true);
        assert(irm.borrowRateView(p,M.market(id))==uint256(0.05e18)/365 days);
        _accrue("floor with missing PPS");
        assert(_debt()>600.57e18 && _debt()<600.58e18 && irm.highWaterPps(id)==1e18);
        _exitNew();
    }
    function testSingleIrmKeepsIndependentMarketCheckpoints() external {
        _borrow(600e18);
        PpsMarketParams memory earlier=p;
        bytes32 earlyId=id;
        _advance(1.01e18);
        p.oracle=address(new PpsTestOracle());
        id=keccak256(abi.encode(p));
        M.createMarket(p);
        assert(irm.highWaterPps(id)==1.01e18 && irm.highWaterPps(earlyId)==1e18);
        _accrue("empty second market");
        p=earlier; id=earlyId;
        _accrue("earned first market");
        assert(_debt()==602999993749788723600);
    }
    function testAprBoundsGetterExposesConfiguredRatesWithinRounding() external {
        _openNew([uint256(0.2e18),0.35e18,0.5e18,0.6e18,0.05e18,0.08e18]);
        (uint256 floor,uint256 ceiling)=irm.aprBounds();
        assert(floor<=0.05e18 && 0.05e18-floor<365 days);
        assert(ceiling<=0.08e18 && 0.08e18-ceiling<365 days);
        assert(irm.shareSample()==1e18 && irm.minYieldShare()==0.2e18 &&
            irm.kinkYieldShare()==0.35e18 && irm.maxYieldShare()==0.5e18 && irm.kinkUtilization()==0.6e18);
    }
    function testMalformedPpsLengthPreservesDebtAndWatermark() external {
        _borrow(600e18);
        _advance(1.01e18); coll.setShortResult(true);
        _accrue("short PPS result");
        assert(_debt()==600e18 && irm.highWaterPps(id)==1e18);
        _advance(1.01e18); coll.setShortResult(false);
        _accrue("valid PPS after short result");
        assert(_debt()==602999993749788723600);
    }
    function testRestartAfterEmptyDebtAtLowerPps() external {
        _borrow(600e18); _advance(1.01e18); _accrue("first cycle accrual");
        (,uint128 b,)=M.position(id,address(this));
        _snap("before emptying cycle"); M.repay(p,0,b,address(this),""); _snap("after emptying cycle");
        assert(_debt()==0);
        _advance(0.9e18); _borrow(600e18); assert(irm.highWaterPps(id)==0.9e18);
        _advance(0.909e18); _accrue("restart gain");
        assert(_debt()>602.99e18 && _debt()<603.01e18);
    }
    function testIrmViewRejectsWrongMarketBinding() external {
        PpsMarketParams memory wrong=p;
        wrong.irm=NEW;
        (bool ok,bytes memory reason)=address(irm).staticcall(abi.encodeCall(irm.borrowRateView,(wrong,M.market(id))));
        assert(!ok && bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidMarket.selector);
        assert(irm.highWaterPps(id)==1e18 && _debt()==0);
    }
    function testWrongCallerLeavesStateUnchanged() external {
        bytes32 initial=id;
        (bool ok,bytes memory reason)=address(irm).call(abi.encodeCall(irm.borrowRate,(p,M.market(id))));
        assert(!ok && bytes4(reason)==CurveYieldRealizedPpsIRM.NotMorpho.selector && irm.highWaterPps(initial)==1e18);
    }
    function testPpsSourceConfigurationIsExposed() external view {
        (bool ok,bytes memory out)=address(irm).staticcall(abi.encodeWithSignature("ppsSource()"));
        require(ok && out.length==32, "Missing configurable PPS source");
        assert(abi.decode(out,(address))==address(coll));
        (ok,out)=address(irm).staticcall(abi.encodeWithSignature("ppsSelector()"));
        require(ok && out.length==32, "Missing configurable PPS selector");
        assert(abi.decode(out,(bytes4))==PpsTestToken.convertToAssets.selector);
    }

    function _openSeparate(address source,bytes4 selector,uint256 sample,uint256 cap) internal {
        _snap("pre base collateral release");
        M.withdrawCollateral(p,1000e18,address(this),address(this));
        _snap("post base collateral release");
        _initFeed(address(coll),source,selector,sample,0,0.5e18,1e18,cap);
        _snap("pre funding"); M.supply(p,1200e18,0,address(this),""); _snap("post funding");
        _snap("pre collateral"); M.supplyCollateral(p,1600e18,address(this),""); _snap("post collateral");
    }
    function _scale(uint256 start,uint256 end,uint256 sample) internal {
        SeparatePpsFeed source=new SeparatePpsFeed(start);
        bytes4 selector=sample==0 ? bytes4(keccak256("currentSharePrice()")) : SeparatePpsFeed.sampleShares.selector;
        _openSeparate(address(source),selector,sample,3.65e18);
        assert(irm.ppsSource()==address(source) && irm.ppsSelector()==selector && irm.shareSample()==sample);
        _borrow(600e18);
        assert(irm.highWaterPps(id)==start*(sample==0 ? 1 : sample));
        _advance(1.2e18); // The collateral's own PPS must not control the new market.
        _accrue("unchanged external PPS");
        assert(_debt()==600e18);
        vm.warp(vm.getBlockTimestamp()+7 days); source.setQuote(end);
        _accrue("1 pct external PPS");
        assert(_debt()==602999993749788723600 && irm.highWaterPps(id)==end*(sample==0 ? 1 : sample));
        _exitNew();
    }
    function testIndependentSourceZeroDecimals() external { _scale(100,101,0); }
    function testIndependentSourceSixDecimals() external { _scale(1e6,101e4,0); }
    function testIndependentSourceEightDecimals() external { _scale(1e8,101e6,0); }
    function testIndependentSourceEighteenDecimals() external { _scale(1e18,101e16,0); }
    function testIndependentSourceThirtySixDecimals() external { _scale(1e36,101e34,0); }
    function testIndependentSourceCustomFixedArg() external { _scale(100,101,91); }
    function testRejectInvalidPpsSource() external {
        try new CurveYieldRealizedPpsIRM(address(M),address(coll),NEW,bytes4(keccak256("currentSharePrice()")),
            0,0,0.5e18,1e18,0.5e18,0,10e18)
            returns(CurveYieldRealizedPpsIRM) { revert("accepted missing source"); }
        catch(bytes memory reason) { assert(bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidParameter.selector); }
    }
    function testRejectInvalidPpsSelector() external {
        SeparatePpsFeed source=new SeparatePpsFeed(1e6);
        try new CurveYieldRealizedPpsIRM(address(M),address(coll),address(source),bytes4(keccak256("notPresent()")),
            0,0,0.5e18,1e18,0.5e18,0,10e18)
            returns(CurveYieldRealizedPpsIRM) { revert("accepted unsupported selector"); }
        catch(bytes memory reason) { assert(bytes4(reason)==CurveYieldRealizedPpsIRM.InvalidParameter.selector); }
    }
    function testOneThousandPercentAprCapAndNoCarry() external {
        SeparatePpsFeed source=new SeparatePpsFeed(1e6);
        _openSeparate(address(source),bytes4(keccak256("currentSharePrice()")),0,10e18);
        (,uint256 maximum)=irm.aprBounds();
        assert(maximum<=10e18 && 10e18-maximum<365 days);
        _borrow(600e18);
        vm.warp(vm.getBlockTimestamp()+1 days); source.setQuote(2e6);
        assert(irm.borrowRateView(p,M.market(id))==317097919837);
        _accrue("1000 pct APR ceiling");
        assert(_debt()==616665595590903772800 && irm.highWaterPps(id)==2e6);
        vm.warp(vm.getBlockTimestamp()+7 days); _accrue("no carry from ceiling");
        assert(_debt()==616665595590903772800);
        _exitNew();
    }
}
