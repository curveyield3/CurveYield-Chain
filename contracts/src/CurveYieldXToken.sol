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

/// @notice SushiBar-style proportional-share vault with configurable share fees.
/// @dev Supports a conventional exact-transfer, non-rebasing ERC20 underlying.
///      Derived from the original SushiBar enter/leave share-accounting model:
///      https://github.com/levx-me/sushiswap-core/blob/master/contracts/SushiBar.sol
contract CurveYieldXToken is ERC20, IERC4626, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 private constant BPS = 10_000;
    IERC20 public immutable sushi; // Retain the SushiBar asset getter.
    uint8 private immutable _assetDecimals;

    address public feeRecipient;
    uint16 public transferTaxBps;
    uint16 public transferBurnBps;
    uint16 public withdrawTaxBps;
    uint16 public withdrawBurnBps;
    uint256 public requestFee;
    uint64 public requestDelay;
    uint64 public requestDuration;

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
    error NativeFeeFailed();
    error AssetTransferMismatch();
    error ZeroShares();
    error InsufficientShares();

    event FeesConfigured(uint16 transferTax, uint16 transferBurn, uint16 withdrawTax, uint16 withdrawBurn);
    event RequestTermsConfigured(uint256 fee, uint64 delay, uint64 duration);
    event FeeRecipientConfigured(address indexed recipient);
    event PathConfigured(uint256 indexed id, address[] nodes);
    event ExemptionRequested(address indexed caller, address indexed from, address indexed to, uint256 start, uint256 end, uint256 fee);
    event TransferCharges(address indexed from, address indexed to, uint256 taxShares, uint256 burnedShares);
    event WithdrawalCharges(address indexed owner, uint256 taxShares, uint256 extraBurnedShares);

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
        sushi = IERC20(address(underlying));
        _assetDecimals = underlying.decimals();
        feeRecipient = recipient_;
        _setRequestTerms(requestFee_, requestDelay_, requestDuration_);
        emit FeeRecipientConfigured(recipient_);
    }

    function decimals() public view override(ERC20, IERC20Metadata) returns (uint8) {
        return _assetDecimals;
    }

    function asset() external view returns (address) { return address(sushi); }
    function totalAssets() public view returns (uint256) { return sushi.balanceOf(address(this)); }

    // SushiBar accounting, extended with explicit rounding for ERC4626.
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
        return totalAssets() == 0 ? shares : _assets(shares, Math.Rounding.Ceil);
    }

    function _exitNetShares(uint256 shares) private view returns (uint256) {
        return Math.mulDiv(shares, BPS - uint256(withdrawTaxBps) - withdrawBurnBps, BPS);
    }
    function previewRedeem(uint256 shares) public view returns (uint256) {
        return convertToAssets(_exitNetShares(shares));
    }
    function previewWithdraw(uint256 assets) public view returns (uint256) {
        uint256 net = _shares(assets, Math.Rounding.Ceil);
        return Math.mulDiv(net, BPS, BPS - uint256(withdrawTaxBps) - withdrawBurnBps, Math.Rounding.Ceil);
    }

    function maxDeposit(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxMint(address receiver) external pure returns (uint256) {
        return receiver == address(0) ? 0 : type(uint256).max;
    }
    function maxRedeem(address owner_) public view returns (uint256) { return balanceOf(owner_); }
    function maxWithdraw(address owner_) external view returns (uint256) { return previewRedeem(balanceOf(owner_)); }

    function enter(uint256 amount) external { deposit(amount, msg.sender); }
    function leave(uint256 shares) external { redeem(shares, msg.sender, msg.sender); }

    function deposit(uint256 assets, address receiver) public nonReentrant returns (uint256 shares) {
        shares = previewDeposit(assets);
        if (assets != 0 && shares == 0) revert ZeroShares();
        _depositAssets(assets, shares, receiver);
    }
    function mint(uint256 shares, address receiver) public nonReentrant returns (uint256 assets) {
        assets = previewMint(shares);
        _depositAssets(assets, shares, receiver);
    }
    function _depositAssets(uint256 assets, uint256 shares, address receiver) private {
        uint256 beforeAssets = totalAssets();
        if (assets != 0) sushi.safeTransferFrom(msg.sender, address(this), assets);
        if (totalAssets() != beforeAssets + assets) revert AssetTransferMismatch();
        _mint(receiver, shares);
        emit Deposit(msg.sender, receiver, assets, shares);
    }

    function withdraw(uint256 assets, address receiver, address owner_) public nonReentrant returns (uint256 shares) {
        if (assets > previewRedeem(balanceOf(owner_))) revert InsufficientShares();
        shares = previewWithdraw(assets);
        _withdrawAssets(assets, shares, receiver, owner_);
    }
    function redeem(uint256 shares, address receiver, address owner_) public nonReentrant returns (uint256 assets) {
        if (shares > balanceOf(owner_)) revert InsufficientShares();
        assets = previewRedeem(shares);
        _withdrawAssets(assets, shares, receiver, owner_);
    }
    function _withdrawAssets(uint256 assets, uint256 shares, address receiver, address owner_) private {
        if (receiver == address(0) || shares > balanceOf(owner_)) revert InvalidConfiguration();
        if (msg.sender != owner_) _spendAllowance(owner_, msg.sender, shares);
        uint256 deductions = shares - _exitNetShares(shares);
        uint256 rate = uint256(withdrawTaxBps) + withdrawBurnBps;
        // Allocate rounding residual to burn when a burn rate is configured.
        uint256 tax = rate == 0 ? 0 : Math.mulDiv(deductions, withdrawTaxBps, rate);
        if (tax != 0) super._update(owner_, feeRecipient, tax);
        _burn(owner_, shares - tax); // redemption shares + extra burn
        if (assets != 0 && receiver != address(this)) {
            uint256 beforeAssets = totalAssets();
            uint256 beforeReceiver = sushi.balanceOf(receiver);
            sushi.safeTransfer(receiver, assets);
            if (totalAssets() != beforeAssets - assets || sushi.balanceOf(receiver) != beforeReceiver + assets) {
                revert AssetTransferMismatch();
            }
        }
        emit Withdraw(msg.sender, receiver, owner_, assets, shares);
        if (deductions != 0) emit WithdrawalCharges(owner_, tax, deductions - tax);
    }

    function setFees(uint16 transferTax, uint16 transferBurn, uint16 withdrawTax, uint16 withdrawBurn) external onlyOwner {
        if (uint256(transferTax) + transferBurn >= BPS || uint256(withdrawTax) + withdrawBurn >= BPS) {
            revert InvalidConfiguration();
        }
        transferTaxBps = transferTax;
        transferBurnBps = transferBurn;
        withdrawTaxBps = withdrawTax;
        withdrawBurnBps = withdrawBurn;
        emit FeesConfigured(transferTax, transferBurn, withdrawTax, withdrawBurn);
    }
    function setFeeRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert InvalidConfiguration();
        feeRecipient = recipient;
        emit FeeRecipientConfigured(recipient);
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

    /// @notice Overwrites caller's prior request. Valid on [start, end).
    function requestExemption(address from, address to) external payable nonReentrant {
        if (from == address(0) || to == address(0) || (msg.sender != from && msg.sender != to) || msg.value != requestFee) {
            revert InvalidRequest();
        }
        uint256 start = block.number + requestDelay;
        uint256 end = start + requestDuration;
        requests[msg.sender] = Request(from, to, start, end);
        if (msg.value != 0) {
            (bool ok,) = payable(feeRecipient).call{value: msg.value}("");
            if (!ok) revert NativeFeeFailed();
        }
        emit ExemptionRequested(msg.sender, from, to, start, end, msg.value);
    }
    function _active(address requester, address from, address to) private view returns (bool) {
        Request storage r = requests[requester];
        return r.from == from && r.to == to && block.number >= r.start && block.number < r.end;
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
        if (id > _paths.length || (id == _paths.length && n == 0)) revert InvalidConfiguration();
        if (id == _paths.length) _paths.push();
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
        if (balanceOf(from) < value) revert ERC20InsufficientBalance(from, balanceOf(from), value);
        bool pathExempt = from != to && _advancePaths(from, to);
        if (pathExempt || hasActiveExemption(from, to)) {
            super._update(from, to, value);
            return;
        }
        uint256 tax = Math.mulDiv(value, transferTaxBps, BPS);
        uint256 burn = Math.mulDiv(value, transferBurnBps, BPS);
        if (tax != 0) super._update(from, feeRecipient, tax);
        if (burn != 0) super._update(from, address(0), burn);
        super._update(from, to, value - tax - burn);
        if (tax != 0 || burn != 0) emit TransferCharges(from, to, tax, burn);
    }
}
