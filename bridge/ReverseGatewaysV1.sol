// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.0;

import "./ethereum/gateway/L1OrbitReverseCustomGateway.sol";
import "./arbitrum/gateway/L2ReverseCustomGateway.sol";

/// @notice Native reverse gateway, initialized atomically at deployment.
contract CurveYieldL1ReverseGateway is L1OrbitReverseCustomGateway {
    constructor(address child, address parentRouter, address inbox_, address owner_) {
        initialize(child, parentRouter, inbox_, owner_);
    }
}

/// @notice Native reverse gateway, initialized atomically at deployment.
contract CurveYieldL2ReverseGateway is L2ReverseCustomGateway {
    constructor(address parent, address childRouter) {
        initialize(parent, childRouter);
    }
}
