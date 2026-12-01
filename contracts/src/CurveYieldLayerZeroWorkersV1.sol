// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

interface ICurveYieldReceiveULNV1 {
    function verify(bytes calldata packetHeader, bytes32 payloadHash, uint64 confirmations) external;
}
interface ICurveYieldSendULNV1 {
    function withdrawFee(address to, uint256 amount) external;
}

/// @dev Independent implementation of the public LayerZero V2 worker ABIs.
/// Fees are explicitly set in local native wei by the owner; no commercial fee floor.
abstract contract CurveYieldFeeWorkerV1 is Ownable {
    address public immutable sendLibrary;
    uint32 public immutable remoteEid;
    uint256 public fee;
    event FeeSet(uint256 fee);

    constructor(address owner_, address sendLibrary_, uint32 remoteEid_, uint256 fee_) Ownable(owner_) {
        require(sendLibrary_.code.length != 0 && remoteEid_ != 0, "invalid route");
        sendLibrary = sendLibrary_;
        remoteEid = remoteEid_;
        fee = fee_;
    }
    function setFee(uint256 fee_) external onlyOwner {
        fee = fee_;
        emit FeeSet(fee_);
    }
    function withdrawFee(address to, uint256 amount) external onlyOwner {
        ICurveYieldSendULNV1(sendLibrary).withdrawFee(to, amount);
    }
    function _quote(uint32 dstEid) internal view returns (uint256) {
        require(dstEid == remoteEid, "unsupported route");
        return fee;
    }
    modifier onlySendLibrary() {
        require(msg.sender == sendLibrary, "not send library");
        _;
    }
}

/// @notice CurveYield's fourth REQUIRED DVN. Signer sends attestation transactions
/// directly after independent source-chain validation; the native receive library records
/// this contract, not the signer, as the verifier.
contract CurveYieldDVNV1 is CurveYieldFeeWorkerV1 {
    struct AssignJobParam {
        uint32 dstEid;
        bytes packetHeader;
        bytes32 payloadHash;
        uint64 confirmations;
        address sender;
    }
    address public immutable receiveLibrary;
    address public verifier;
    event VerifierSet(address indexed verifier);

    constructor(address owner_, address sendLibrary_, address receiveLibrary_, uint32 remoteEid_, address verifier_, uint256 fee_)
        CurveYieldFeeWorkerV1(owner_, sendLibrary_, remoteEid_, fee_)
    {
        require(receiveLibrary_.code.length != 0 && verifier_ != address(0), "invalid verifier");
        receiveLibrary = receiveLibrary_;
        verifier = verifier_;
    }
    function setVerifier(address verifier_) external onlyOwner {
        require(verifier_ != address(0), "zero verifier");
        verifier = verifier_;
        emit VerifierSet(verifier_);
    }
    function getFee(uint32 dstEid, uint64, address, bytes calldata) external view returns (uint256) {
        return _quote(dstEid);
    }
    function assignJob(AssignJobParam calldata param, bytes calldata) external payable onlySendLibrary returns (uint256) {
        return _quote(param.dstEid);
    }
    function attest(bytes calldata packetHeader, bytes32 payloadHash, uint64 confirmations) external {
        require(msg.sender == verifier, "not verifier");
        require(packetHeader.length == 81 && uint32(bytes4(packetHeader[9:13])) == remoteEid, "invalid source");
        ICurveYieldReceiveULNV1(receiveLibrary).verify(packetHeader, payloadHash, confirmations);
    }
}

/// @notice Self-operated executor fee/assignment endpoint. Delivery remains permissionless
/// through native commitVerification/lzReceive/lzCompose; no signing privilege is granted.
/// The operator funds execution; the flat fee is a configurable subsidy, not a gas guarantee.
contract CurveYieldExecutorV1 is CurveYieldFeeWorkerV1 {
    constructor(address owner_, address sendLibrary_, uint32 remoteEid_, uint256 fee_)
        CurveYieldFeeWorkerV1(owner_, sendLibrary_, remoteEid_, fee_) {}
    function getFee(uint32 dstEid, address, uint256, bytes calldata) external view returns (uint256) {
        return _quote(dstEid);
    }
    function assignJob(uint32 dstEid, address, uint256, bytes calldata) external onlySendLibrary returns (uint256) {
        return _quote(dstEid);
    }
}
