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

/// @notice ERC4626 proportional-share vault with configurable withdrawal fee and untaxed transfers.
/// @dev Origin/local vault: bridge escrow uses ordinary ERC20 transfers. Shares may only be minted against local underlying.
/// @dev Supports a conventional exact-transfer, non-rebasing ERC20 underlying.
///      Derived from the original SushiBar enter/leave share-accounting model:
///      https://github.com/levx-me/sushiswap-core/blob/master/contracts/SushiBar.sol
contract CurveYieldXTokenExternal is ERC20, IERC4626, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 private constant RATE_SCALE = 100_000;
    IERC20 private immutable _underlying;
    uint8 private immutable _assetDecimals;

    address public feeRecipient;
    // Rate uses 1/100,000 of the charged share amount.
    uint16 public withdrawFeeRate;

    // Only explicitly funded rewards are locked; ordinary donations retain their existing behavior.
    uint64 public rewardUnlockTime;
    uint64 private _rewardUnlockStart;
    uint64 public rewardUnlockEnd;
    uint256 private _rewardAmount;

    error InvalidConfiguration();
    error AssetTransferMismatch();
    error ZeroShares();
    error InsufficientShares();

    event WithdrawFeeConfigured(uint16 withdrawFee);
    event FeeRecipientConfigured(address indexed recipient);
    event WithdrawalCharges(address indexed owner, uint256 taxShares, uint256 extraBurnedShares);
    event RewardUnlockTimeConfigured(uint64 duration);
    event RewardsAdded(address indexed funder, uint256 amount, uint256 locked, uint64 unlockEnd);

    constructor(
        IERC20Metadata underlying,
        string memory name_,
        string memory symbol_,
        address owner_,
        address recipient_
    )
        ERC20(name_, symbol_) Ownable(owner_)
    {
        if (address(underlying) == address(0) || recipient_ == address(0)) revert InvalidConfiguration();
        _underlying = IERC20(address(underlying));
        _assetDecimals = underlying.decimals();
        feeRecipient = recipient_;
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

    function previewRedeem(uint256 shares) public view returns (uint256) {
        return _previewRedeem(shares, withdrawFeeRate);
    }
    function previewWithdraw(uint256 assets) public view returns (uint256) {
        return _previewWithdraw(assets, withdrawFeeRate);
    }
    function maxDeposit(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxMint(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxRedeem(address owner_) public view returns (uint256) { return balanceOf(owner_); }
    function maxWithdraw(address owner_) external view returns (uint256) { return _previewRedeem(balanceOf(owner_), withdrawFeeRate); }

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
        uint256 rate = withdrawFeeRate;
        if (assets > _previewRedeem(balanceOf(owner_), rate)) revert InsufficientShares();
        shares = _previewWithdraw(assets, rate);
        _withdrawAssets(assets, shares, receiver, owner_, rate);
    }
    function redeem(uint256 shares, address receiver, address owner_) public nonReentrant returns (uint256 assets) {
        if (shares > balanceOf(owner_)) revert InsufficientShares();
        uint256 rate = withdrawFeeRate;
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

    function setWithdrawFee(uint16 withdrawFee) external onlyOwner {
        if (withdrawFee > 10000) revert InvalidConfiguration();
        withdrawFeeRate = withdrawFee;
        emit WithdrawFeeConfigured(withdrawFee);
    }
    function setFeeRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert InvalidConfiguration();
        feeRecipient = recipient;
        emit FeeRecipientConfigured(recipient);
    }
}
