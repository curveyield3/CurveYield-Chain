// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Bridge representation of CYDx shares. The canonical vault is on CurveYield.
/// @dev The gateway is solely responsible for authenticated, backed cross-chain issuance.
contract CurveYieldXTokenExternal is ERC20, Ownable {
    uint256 private constant RATE_SCALE = 100_000;
    address public immutable gateway;
    // Counterpart token address; uses the Arbitrum IArbToken ABI name.
    address public immutable l1Address;

    address public taxRecipient1;
    address public taxRecipient2;
    address public gasFeeRecipient;
    uint16 public transferTaxRate1;
    uint16 public transferTaxRate2;
    uint256 public requestFee = 0.00002 ether;
    uint64 public requestDelay;
    uint64 public requestDuration;

    struct Request {
        address from;
        address to;
        uint256 start;
        uint256 end;
    }
    mapping(address => Request) public requests;

    error InvalidConfiguration();
    error InvalidRequest();
    error NativeFeeFailed();

    event TransferTaxesConfigured(address indexed recipient1, uint16 rate1, address indexed recipient2, uint16 rate2);
    event GasFeeRecipientConfigured(address indexed recipient);
    event RequestTermsConfigured(uint256 fee, uint64 delay, uint64 duration);
    event ExemptionRequested(address indexed caller, address indexed from, address indexed to, uint256 start, uint256 end, uint256 fee);
    event TransferCharges(address indexed from, address indexed to, uint256 tax1, uint256 tax2);
    error OnlyGateway();

    constructor(address gateway_, address counterpart_, address owner_, uint64 delay, uint64 duration)
        ERC20("CurveYield Vault", "CYDx") Ownable(owner_) {
        if (duration == 0) revert InvalidConfiguration();
        requestDelay = delay;
        requestDuration = duration;
        gasFeeRecipient = owner_;
        if (gateway_ == address(0) || counterpart_ == address(0)) revert InvalidConfiguration();
        gateway = gateway_;
        l1Address = counterpart_;
    }

    modifier onlyGateway() {
        if (msg.sender != gateway) revert OnlyGateway();
        _;
    }

    function bridgeMint(address account, uint256 amount) external onlyGateway {
        _mint(account, amount);
    }

    function bridgeBurn(address account, uint256 amount) external onlyGateway {
        _burn(account, amount);
    }

    function setTransferTaxes(address recipient1, uint16 rate1, address recipient2, uint16 rate2) external onlyOwner {
        if (rate1 > 125 || rate2 > 125 || (rate1 != 0 && recipient1 == address(0)) || (rate2 != 0 && recipient2 == address(0))) {
            revert InvalidConfiguration();
        }
        taxRecipient1 = recipient1;
        transferTaxRate1 = rate1;
        taxRecipient2 = recipient2;
        transferTaxRate2 = rate2;
        emit TransferTaxesConfigured(recipient1, rate1, recipient2, rate2);
    }

    function setGasFeeRecipient(address recipient) external onlyOwner {
        if (recipient == address(0)) revert InvalidConfiguration();
        gasFeeRecipient = recipient;
        emit GasFeeRecipientConfigured(recipient);
    }

    function setRequestTerms(uint256 fee, uint64 delay, uint64 duration) external onlyOwner {
        if (duration == 0) revert InvalidConfiguration();
        requestFee = fee;
        requestDelay = delay;
        requestDuration = duration;
        emit RequestTermsConfigured(fee, delay, duration);
    }

    /// @notice Overwrites caller's prior request. Valid on [start, end) in Unix seconds.
    function requestExemption(address from, address to) external payable {
        if (from == address(0) || to == address(0) || (msg.sender != from && msg.sender != to) || msg.value != requestFee) {
            revert InvalidRequest();
        }
        uint256 start = block.timestamp + requestDelay;
        uint256 end = start + requestDuration;
        requests[msg.sender] = Request(from, to, start, end);
        emit ExemptionRequested(msg.sender, from, to, start, end, msg.value);
        if (msg.value != 0) {
            (bool ok,) = payable(gasFeeRecipient).call{value: msg.value}("");
            if (!ok) revert NativeFeeFailed();
        }
    }
    function _active(address requester, address from, address to) private view returns (bool) {
        Request storage r = requests[requester];
        return r.from == from && r.to == to && block.timestamp >= r.start && block.timestamp < r.end;
    }
    function hasActiveExemption(address from, address to) public view returns (bool) {
        return _active(from, from, to) || (from != to && _active(to, from, to));
    }

    function _update(address from, address to, uint256 value) internal override {
        if (from != address(0) && to != address(0) && value != 0) {
            uint256 tax1 = Math.mulDiv(value, transferTaxRate1, RATE_SCALE);
            uint256 tax2 = Math.mulDiv(value, transferTaxRate2, RATE_SCALE);
            if ((tax1 != 0 || tax2 != 0) && !hasActiveExemption(from, to)) {
                uint256 balance = balanceOf(from);
                if (balance < value) revert ERC20InsufficientBalance(from, balance, value);
                if (tax1 != 0) super._update(from, taxRecipient1, tax1);
                if (tax2 != 0) super._update(from, taxRecipient2, tax2);
                value -= tax1 + tax2;
                emit TransferCharges(from, to, tax1, tax2);
            }
        }
        super._update(from, to, value);
    }
}
