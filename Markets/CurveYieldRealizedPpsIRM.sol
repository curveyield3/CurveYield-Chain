// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

// Morpho Blue ABI and utilization interpolation derived from CurveYieldCollateralYieldIRMV3.
// Integration base: verified Fraxtal CurveYieldOmniIRMFactoryV2, template 0.
struct PpsMarketParams {
    address loanToken;
    address collateralToken;
    address oracle;
    address irm;
    uint256 lltv;
}
struct PpsMarket {
    uint128 totalSupplyAssets;
    uint128 totalSupplyShares;
    uint128 totalBorrowAssets;
    uint128 totalBorrowShares;
    uint128 lastUpdate;
    uint128 fee;
}

/// @notice Prices realized collateral PPS growth using pre-accrual market utilization.
/// @dev No vault APR feed. Above-ceiling gains are discarded, not charged later.
contract CurveYieldRealizedPpsIRM {
    uint256 private constant WAD = 1e18;
    uint256 private constant HARD_CEILING_APR = 10e18;
    // Yield share and annualized APR are separate bounds.
    uint256 private constant MAX_YIELD_SHARE = 3e18;
    address public immutable MORPHO;
    address public immutable collateral;
    address public immutable ppsSource;
    bytes4 public immutable ppsSelector;
    uint256 public immutable shareSample;
    uint256 public immutable minYieldShare;
    uint256 public immutable kinkYieldShare;
    uint256 public immutable maxYieldShare;
    uint256 public immutable kinkUtilization;
    uint256 private immutable floorRate;
    uint256 private immutable ceilingRate;

    mapping(bytes32 => uint256) public highWaterPps;
    error InvalidParameter();
    error InvalidMarket();
    error NotMorpho();

    /// @param shareSample_ Zero for a no-arg PPS read, otherwise the fixed ABI word passed to the selector.
    /// @param minApr_ Simple annual APR floor, WAD-scaled, including during flat or missing PPS reads.
    /// @param maxApr_ Simple annual APR ceiling, WAD-scaled, maximum 1,000%.
    constructor(
        address morpho_, address collateral_, address ppsSource_, bytes4 ppsSelector_, uint256 shareSample_,
        uint256 minShare_, uint256 kinkShare_, uint256 maxShare_, uint256 kinkUtilization_,
        uint256 minApr_, uint256 maxApr_
    ) {
        if (morpho_.code.length == 0 || collateral_.code.length == 0 ||
            minShare_ > kinkShare_ || kinkShare_ > maxShare_ || maxShare_ > MAX_YIELD_SHARE ||
            kinkUtilization_ == 0 || kinkUtilization_ >= WAD ||
            minApr_ > maxApr_ || maxApr_ == 0 || maxApr_ > HARD_CEILING_APR) revert InvalidParameter();
        MORPHO = morpho_;
        collateral = collateral_;
        ppsSource = ppsSource_;
        ppsSelector = ppsSelector_;
        shareSample = shareSample_;
        minYieldShare = minShare_;
        kinkYieldShare = kinkShare_;
        maxYieldShare = maxShare_;
        kinkUtilization = kinkUtilization_;
        floorRate = minApr_ / 365 days;
        ceilingRate = maxApr_ / 365 days;
        if (_readPps() == 0) revert InvalidParameter();
    }

    function aprBounds() external view returns (uint256 minApr, uint256 maxApr) {
        return (floorRate * 365 days, ceilingRate * 365 days);
    }

    function borrowRate(PpsMarketParams calldata p, PpsMarket calldata m) external returns (uint256 rate) {
        if (msg.sender != MORPHO) revert NotMorpho();
        bytes32 id = _marketId(p);
        uint256 previous = highWaterPps[id];
        uint256 next;
        (rate, next) = _quote(previous, m);
        if (next != previous) highWaterPps[id] = next;
    }

    function borrowRateView(PpsMarketParams calldata p, PpsMarket calldata m) external view returns (uint256 rate) {
        (rate,) = _quote(highWaterPps[_marketId(p)], m);
    }

    function _marketId(PpsMarketParams calldata p) private view returns (bytes32) {
        if (p.irm != address(this) || p.collateralToken != collateral) revert InvalidMarket();
        return keccak256(abi.encode(p));
    }

    function _quote(uint256 previous, PpsMarket calldata m) private view returns (uint256 rate, uint256 next) {
        uint256 pps = _readPps();
        if (m.totalBorrowAssets == 0) return (floorRate, pps);
        next = pps > previous ? pps : previous;
        uint256 elapsed = block.timestamp > m.lastUpdate ? block.timestamp - m.lastUpdate : 0;
        if (previous == 0 || pps <= previous || elapsed == 0) return (floorRate, next);
        uint256 growth = (pps - previous) * WAD / previous;
        uint256 u = m.totalBorrowAssets >= m.totalSupplyAssets
            ? WAD : uint256(m.totalBorrowAssets) * WAD / m.totalSupplyAssets;
        uint256 share = u <= kinkUtilization
            ? minYieldShare + (kinkYieldShare - minYieldShare) * u / kinkUtilization
            : kinkYieldShare + (maxYieldShare - kinkYieldShare) * (u - kinkUtilization) / (WAD - kinkUtilization);
        uint256 charge = growth * share / WAD;
        // A conservative inverse of Morpho's cubic compounding polynomial.
        // The cap on the resulting per-second rate is independent of realized growth.
        rate = charge * WAD / (WAD + charge / 2) / elapsed;
        if (rate < floorRate) rate = floorRate;
        if (rate > ceilingRate) rate = ceilingRate;
    }

    function _readPps() private view returns (uint256 pps) {
        uint256 sample = shareSample;
        bytes4 selector = ppsSelector;
        bytes memory data = sample == 0 ? abi.encodeWithSelector(selector) : abi.encodeWithSelector(selector, sample);
        address target = ppsSource;
        // Bounded read: preserve repay/withdraw liveness if the vault's quote fails.
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            let ok := staticcall(150000, target, add(data, 32), mload(data), ptr, 32)
            if and(ok, eq(returndatasize(), 32)) {
                pps := mload(ptr)
            }
        }
        if (pps > type(uint128).max) return 0;
    }
}
