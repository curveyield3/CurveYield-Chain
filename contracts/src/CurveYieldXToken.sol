// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IWrappedCYD { function deposit() external payable; }

/// @notice ERC4626 proportional-share vault with configurable share fees.
/// @dev Supports a conventional exact-transfer, non-rebasing ERC20 underlying.
///      Derived from the original SushiBar enter/leave share-accounting model:
///      https://github.com/levx-me/sushiswap-core/blob/master/contracts/SushiBar.sol
contract CurveYieldXToken is ERC20, IERC4626, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 private constant RATE_SCALE = 100_000;
    IERC20 private immutable _underlying;
    uint8 private immutable _assetDecimals;

    address public feeRecipient;
    address public gasFeeRecipient;
    address public bridgeGateway;
    address public l1Address;
    // Rates use 1/100,000 of the charged share amount.
    uint16 public transferTaxRate;
    uint16 public transferBurnRate;
    uint16 public withdrawFeeRate;
    mapping(address => bool) public withdrawFeeExempt;
    uint256 public requestFee;
    uint64 public requestDelay;
    uint64 public requestDuration;

    // Only explicitly funded rewards are locked; ordinary donations retain their existing behavior.
    uint64 public rewardUnlockTime;
    uint64 private _rewardUnlockStart;
    uint64 public rewardUnlockEnd;
    uint256 private _rewardAmount;

    struct Request {
        address from;
        address to;
        uint256 start;
        uint256 end;
    }
    mapping(address => Request) public requests;

    // Zero address means ANY, permitted only at the first and final positions.
    // Final edge is always taxable; internal edges are exempt.
    struct Path {
        address[] nodes;
        uint128 blockNumber;
        uint128 cursor; // index of current custody address; 0 = inactive
    }
    Path[] private _paths;

    error InvalidConfiguration();
    error InvalidRequest();
    error AssetTransferMismatch();
    error ZeroShares();
    error InsufficientShares();

    event FeesConfigured(uint16 transferTax, uint16 transferBurn, uint16 withdrawFee);
    event WithdrawFeeExemptionConfigured(address indexed holder, bool exempt);
    event RequestTermsConfigured(uint256 fee, uint64 delay, uint64 duration);
    event FeeRecipientConfigured(address indexed recipient);
    event GasFeeRecipientConfigured(address indexed recipient);
    event BridgeGatewayConfigured(address indexed gateway);
    event BridgeCounterpartConfigured(address indexed counterpart);
    event PathConfigured(uint256 indexed id, address[] nodes);
    event ExemptionRequested(address indexed caller, address indexed from, address indexed to, uint256 start, uint256 end, uint256 fee);
    event TransferCharges(address indexed from, address indexed to, uint256 taxShares, uint256 burnedShares);
    event WithdrawalCharges(address indexed owner, uint256 taxShares, uint256 extraBurnedShares);
    event RewardUnlockTimeConfigured(uint64 duration);
    event RewardsAdded(address indexed funder, uint256 amount, uint256 locked, uint64 unlockEnd);

    constructor(
        IERC20Metadata underlying,
        string memory name_,
        string memory symbol_,
        address owner_,
        address recipient_,
        uint256 requestFee_,
        uint64 requestDelay_,
        uint64 requestDuration_
    )
        ERC20(name_, symbol_) Ownable(owner_)
    {
        if (address(underlying) == address(0) || recipient_ == address(0)) revert InvalidConfiguration();
        _underlying = IERC20(address(underlying));
        _assetDecimals = underlying.decimals();
        feeRecipient = recipient_;
        gasFeeRecipient = recipient_;
        _setRequestTerms(requestFee_, requestDelay_, requestDuration_);
        emit FeeRecipientConfigured(recipient_);
    }

    function decimals() public view override(ERC20, IERC20Metadata) returns (uint8) {
        return _assetDecimals;
    }

    function asset() external view returns (address) { return address(_underlying); }
    /// @notice Underlying currently available to share holders, excluding unvested rewards.
    function totalAssets() public view returns (uint256) {
        return _underlying.balanceOf(address(this)) - lockedRewards();
    }

    /// @notice Remaining scheduled rewards, rounded up so they cannot unlock early.
    function lockedRewards() public view returns (uint256) {
        uint256 end = rewardUnlockEnd;
        if (block.timestamp >= end) return 0;
        return Math.mulDiv(_rewardAmount, end - block.timestamp, end - _rewardUnlockStart, Math.Rounding.Ceil);
    }

    /// @notice Set the unlock duration in seconds for future reward funding; zero disables new schedules.
    function setRewardUnlockTime(uint64 duration) external onlyOwner {
        rewardUnlockTime = duration;
        emit RewardUnlockTimeConfigured(duration);
    }

    /// @notice Fund rewards without minting shares, releasing them linearly into the share price.
    /// @dev Overlaps use an amount-weighted average of the old remaining and new durations.
    ///      Round the blended duration toward the existing remaining duration to avoid dust resets.
    function addRewards(uint256 amount) external nonReentrant {
        uint256 duration = rewardUnlockTime;
        if (amount == 0 || duration == 0) revert InvalidConfiguration();
        uint256 locked = lockedRewards();
        uint256 combined = locked + amount;
        if (locked != 0) {
            uint256 remaining = rewardUnlockEnd - block.timestamp;
            duration = duration >= remaining
                ? remaining + Math.mulDiv(amount, duration - remaining, combined)
                : remaining - Math.mulDiv(amount, remaining - duration, combined);
        }
        _receiveAssets(amount);
        _rewardAmount = combined;
        _rewardUnlockStart = uint64(block.timestamp);
        rewardUnlockEnd = _rewardUnlockStart + uint64(duration);
        emit RewardsAdded(msg.sender, amount, combined, rewardUnlockEnd);
    }

    // Proportional share accounting with explicit rounding for ERC4626.
    function _shares(uint256 assets, Math.Rounding rounding) private view returns (uint256) {
        uint256 supply = totalSupply();
        uint256 managed = totalAssets();
        return supply == 0 || managed == 0 ? assets : Math.mulDiv(assets, supply, managed, rounding);
    }

    function _assets(uint256 shares, Math.Rounding rounding) private view returns (uint256) {
        uint256 supply = totalSupply();
        return supply == 0 ? shares : Math.mulDiv(shares, totalAssets(), supply, rounding);
    }

    function convertToShares(uint256 assets) public view returns (uint256) {
        return _shares(assets, Math.Rounding.Floor);
    }
    function convertToAssets(uint256 shares) public view returns (uint256) {
        return _assets(shares, Math.Rounding.Floor);
    }
    function previewDeposit(uint256 assets) public view returns (uint256) { return convertToShares(assets); }
    function previewMint(uint256 shares) public view returns (uint256) {
        uint256 managed = totalAssets();
        uint256 supply = totalSupply();
        return managed == 0 || supply == 0 ? shares : Math.mulDiv(shares, managed, supply, Math.Rounding.Ceil);
    }

    function _withdrawRate(address holder) private view returns (uint256) {
        return withdrawFeeExempt[holder] ? 0 : withdrawFeeRate;
    }
    function _exitNetShares(uint256 shares, uint256 rate) private pure returns (uint256) {
        return Math.mulDiv(shares, RATE_SCALE - rate, RATE_SCALE);
    }
    function _previewRedeem(uint256 shares, uint256 rate) private view returns (uint256) {
        return convertToAssets(_exitNetShares(shares, rate));
    }
    function _previewWithdraw(uint256 assets, uint256 rate) private view returns (uint256) {
        uint256 net = _shares(assets, Math.Rounding.Ceil);
        return Math.mulDiv(net, RATE_SCALE, RATE_SCALE - rate, Math.Rounding.Ceil);
    }

    // ERC4626 previews lack an owner argument; quote the non-exempt rate.
    function previewRedeem(uint256 shares) public view returns (uint256) {
        return _previewRedeem(shares, withdrawFeeRate);
    }
    function previewWithdraw(uint256 assets) public view returns (uint256) {
        return _previewWithdraw(assets, withdrawFeeRate);
    }
    function previewRedeemFor(uint256 shares, address holder) external view returns (uint256) {
        return _previewRedeem(shares, _withdrawRate(holder));
    }
    function previewWithdrawFor(uint256 assets, address holder) external view returns (uint256) {
        return _previewWithdraw(assets, _withdrawRate(holder));
    }

    function maxDeposit(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxMint(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxRedeem(address owner_) public view returns (uint256) { return balanceOf(owner_); }
    function maxWithdraw(address owner_) external view returns (uint256) { return _previewRedeem(balanceOf(owner_), _withdrawRate(owner_)); }

    function deposit(uint256 assets, address receiver) public nonReentrant returns (uint256 shares) {
        shares = previewDeposit(assets);
        if (assets != 0 && shares == 0) revert ZeroShares();
        _depositAssets(assets, shares, receiver);
    }
    function mint(uint256 shares, address receiver) public nonReentrant returns (uint256 assets) {
        assets = previewMint(shares);
        _depositAssets(assets, shares, receiver);
    }
    function _receiveAssets(uint256 assets) private {
        uint256 beforeAssets = _underlying.balanceOf(address(this));
        if (assets != 0) _underlying.safeTransferFrom(msg.sender, address(this), assets);
        if (_underlying.balanceOf(address(this)) != beforeAssets + assets) revert AssetTransferMismatch();
    }
    function _depositAssets(uint256 assets, uint256 shares, address receiver) private {
        _receiveAssets(assets);
        _mint(receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function withdraw(uint256 assets, address receiver, address owner_) public nonReentrant returns (uint256 shares) {
        uint256 rate = _withdrawRate(owner_);
        if (assets > _previewRedeem(balanceOf(owner_), rate)) revert InsufficientShares();
        shares = _previewWithdraw(assets, rate);
        _withdrawAssets(assets, shares, receiver, owner_, rate);
    }
    function redeem(uint256 shares, address receiver, address owner_) public nonReentrant returns (uint256 assets) {
        if (shares > balanceOf(owner_)) revert InsufficientShares();
        uint256 rate = _withdrawRate(owner_);
        assets = _previewRedeem(shares, rate);
        _withdrawAssets(assets, shares, receiver, owner_, rate);
    }
    function _withdrawAssets(uint256 assets, uint256 shares, address receiver, address owner_, uint256 rate) private {
        if (receiver == address(0) || shares > balanceOf(owner_)) revert InvalidConfiguration();
        if (msg.sender != owner_) _spendAllowance(owner_, msg.sender, shares);
        uint256 deductions = shares - _exitNetShares(shares, rate);
        // One fixed 50/50 allocation; an indivisible base-unit remainder is burned.
        uint256 tax = deductions / 2;
        if (tax != 0) super._update(owner_, feeRecipient, tax);
        _burn(owner_, shares - tax); // redemption shares + extra burn
        if (assets != 0 && receiver != address(this)) {
            uint256 beforeAssets = _underlying.balanceOf(address(this));
            uint256 beforeReceiver = _underlying.balanceOf(receiver);
            _underlying.safeTransfer(receiver, assets);
            if (_underlying.balanceOf(address(this)) != beforeAssets - assets || _underlying.balanceOf(receiver) != beforeReceiver + assets) {
                revert AssetTransferMismatch();
            }
        }
        emit Withdraw(msg.sender, receiver, owner_, assets, shares);
        if (deductions != 0) emit WithdrawalCharges(owner_, tax, deductions - tax);
    }

    function setFees(uint16 transferTax, uint16 transferBurn, uint16 withdrawFee) external onlyOwner {
        if (transferTax > 125 || transferBurn > 125 || withdrawFee > 10000) revert InvalidConfiguration();
        transferTaxRate = transferTax;
        transferBurnRate = transferBurn;
        withdrawFeeRate = withdrawFee;
        emit FeesConfigured(transferTax, transferBurn, withdrawFee);
    }
    function setWithdrawFeeExempt(address holder, bool exempt) external onlyOwner {
        withdrawFeeExempt[holder] = exempt;
        emit WithdrawFeeExemptionConfigured(holder, exempt);
    }
    function setFeeRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert InvalidConfiguration();
        feeRecipient = recipient;
        emit FeeRecipientConfigured(recipient);
    }
    function setGasFeeRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert InvalidConfiguration();
        gasFeeRecipient = recipient;
        emit GasFeeRecipientConfigured(recipient);
    }
    /// @notice Set the canonical share escrow gateway; zero disables bridge burn interception.
    function setBridgeGateway(address gateway) external onlyOwner {
        bridgeGateway = gateway;
        emit BridgeGatewayConfigured(gateway);
    }
    /// @notice Arbitrum token counterpart required by the reverse gateway address oracle.
    function setBridgeCounterpart(address counterpart) external onlyOwner {
        l1Address = counterpart;
        emit BridgeCounterpartConfigured(counterpart);
    }
    function setRequestTerms(uint256 fee, uint64 delay, uint64 duration) external onlyOwner {
        _setRequestTerms(fee, delay, duration);
    }
    function _setRequestTerms(uint256 fee, uint64 delay, uint64 duration) private {
        if (duration == 0) revert InvalidConfiguration();
        requestFee = fee;
        requestDelay = delay;
        requestDuration = duration;
        emit RequestTermsConfigured(fee, delay, duration);
    }

    /// @notice Overwrites caller's prior request. Valid on [start, end) in Unix seconds.
    function requestExemption(address from, address to) external payable nonReentrant {
        if (from == address(0) || to == address(0) || (msg.sender != from && msg.sender != to) || msg.value != requestFee) {
            revert InvalidRequest();
        }
        uint256 start = block.timestamp + requestDelay;
        uint256 end = start + requestDuration;
        requests[msg.sender] = Request(from, to, start, end);
        if (msg.value != 0) {
            uint256 shares = previewDeposit(msg.value);
            if (shares == 0) revert ZeroShares();
            IWrappedCYD(address(_underlying)).deposit{value: msg.value}();
            address recipient = gasFeeRecipient;
            _mint(recipient, shares);
            emit Deposit(msg.sender, recipient, msg.value, shares);
            _burn(recipient, shares - shares / 2);
        }
        emit ExemptionRequested(msg.sender, from, to, start, end, msg.value);
    }
    function _active(address requester, address from, address to) private view returns (bool) {
        Request storage r = requests[requester];
        return r.from == from && r.to == to && block.timestamp >= r.start && block.timestamp < r.end;
    }
    function hasActiveExemption(address from, address to) public view returns (bool) {
        return _active(from, from, to) || (from != to && _active(to, from, to));
    }

    function pathCount() external view returns (uint256) { return _paths.length; }
    function getPath(uint256 id) external view returns (address[] memory nodes, uint256 cursor, uint256 lastBlock) {
        Path storage p = _paths[id];
        return (p.nodes, p.blockNumber == block.number ? p.cursor : 0, p.blockNumber);
    }
    /// @notice Append at id == pathCount; replace at an existing id; empty disables.
    function setPath(uint256 id, address[] calldata nodes) external onlyOwner {
        uint256 n = nodes.length;
        if (n != 0) {
            if (n < 3 || nodes[n - 1] != address(0)) revert InvalidConfiguration();
            for (uint256 i = 1; i < n - 1; ++i) {
                if (nodes[i] == address(0)) revert InvalidConfiguration();
            }
        }
        uint256 count = _paths.length;
        if (id > count || (id == count && n == 0)) revert InvalidConfiguration();
        if (id == count) _paths.push();
        Path storage p = _paths[id];
        p.nodes = nodes;
        p.cursor = 0;
        p.blockNumber = 0;
        emit PathConfigured(id, nodes);
    }

    // One cursor per configured pathway, shared by same-block executions.
    // No amount/provenance accounting. A terminal match overrides all internal matches.
    function _advancePaths(address from, address to) private returns (bool) {
        bool exempt;
        bool terminal;
        uint128 current = uint128(block.number);
        for (uint256 i; i < _paths.length; ++i) {
            Path storage p = _paths[i];
            uint256 n = p.nodes.length;
            if (n == 0) continue;
            uint256 stage = p.blockNumber == current ? p.cursor : 0;
            if (stage != 0 && from == p.nodes[stage]) {
                if (stage == n - 2) {
                    terminal = true;
                    p.cursor = 0;
                    continue;
                }
                if (to == p.nodes[stage + 1]) {
                    p.cursor = uint128(stage + 1);
                    exempt = true;
                    continue;
                }
                p.cursor = 0; // unexpected departure from current stage
                stage = 0;
            }
            if (stage == 0 && (p.nodes[0] == address(0) || p.nodes[0] == from) && p.nodes[1] == to) {
                p.blockNumber = current;
                p.cursor = 1;
                exempt = true;
            }
        }
        return exempt && !terminal;
    }

    function _update(address from, address to, uint256 value) internal override {
        // Minting, redemption burns and zero-value transfers are not routing hops.
        if (from == address(0) || to == address(0) || value == 0) {
            super._update(from, to, value);
            return;
        }
        // The reverse gateway must lock/release exact shares without affecting PPS.
        if (msg.sender == bridgeGateway && (from == msg.sender || to == msg.sender)) {
            // An authenticated release to the fixed burn destination destroys escrowed shares.
            super._update(from, from == msg.sender && to == 0x000000000000000000000000000000000000dEaD ? address(0) : to, value);
            return;
        }
        uint256 balance = balanceOf(from);
        if (balance < value) revert ERC20InsufficientBalance(from, balance, value);
        bool pathExempt = from != to && _advancePaths(from, to);
        if (pathExempt || hasActiveExemption(from, to)) {
            super._update(from, to, value);
            return;
        }
        uint256 tax = Math.mulDiv(value, transferTaxRate, RATE_SCALE);
        uint256 burn = Math.mulDiv(value, transferBurnRate, RATE_SCALE);
        if (tax != 0) super._update(from, feeRecipient, tax);
        if (burn != 0) super._update(from, address(0), burn);
        super._update(from, to, value - tax - burn);
        if (tax != 0 || burn != 0) emit TransferCharges(from, to, tax, burn);
    }
}
