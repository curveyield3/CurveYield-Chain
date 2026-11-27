# Phase 0.0.9 — Arbitrum Sepolia deployment preflight (v2)

Recorded 2026-11-27. Public testnet deployment has NOT occurred. Read-only preflight completed using the existing benchmark workflow v11. User explicitly deferred private parent RPC account setup in the previous phase.

## Deployment direction

Use official Arbitrum Chain SDK 0.28.0 with viem 1.21.4, canonical v3.2 RollupCreator, ETH native token, rollup DA (DataAvailabilityCommittee=false), Arbitrum Sepolia parent 421614, and native token bridge. Do not introduce custom rollup contracts. Candidate testnet ID 3333333 and mainnet ID 33333333 had no registry files in ethereum-lists/chains at the time of checking (HTTP 404); absence is not reservation or proof of global uniqueness. Both are proposed only. Existing local development ID 333333 remains unchanged. Existing signer address used in all roles solely for estimation, not a final role assignment.

## Verified public-parent observations

- Parent chain ID: 421614; block 333230457; gas price 20046000 wei.
- Existing blockchain hub signer 1 public address: 0x064256591313eeb86a84a5cbcc4c6460791b96dd; Arbitrum Sepolia balance 0 ETH.
- SDK-selected v3.2 RollupCreator: 0xF5962AD061A1aD6F38F340F5b267b3593cC1Cd7B, 23538 bytes deployed code.
- SDK-selected TokenBridgeCreator: 0x56C486D3786fA26cc61473C499A36Eb9CC1FbD8E, 2202 bytes deployed code.
- Live SDK retryable fee query could not complete and fell back to SDK defaults. Unsigned transaction preparation then failed: "The total cost (gas * gas fee + value) of executing this transaction exceeds the balance of the account." (zero signer balance). No authoritative final deployment gas estimate obtained; no unsigned transaction finalized for execution.
- Blockchain Operations Hub supports Arbitrum One but not Arbitrum Sepolia. Read-only query with chain arbitrum-sepolia returned HTTP 400, CHAIN_NOT_CONFIGURED, "Unknown configured chain". No exposed chain-registration action in current plugin tool inventory. Must enable Arbitrum Sepolia in the authorized blockchain deployment/signing infrastructure before using that signer on this parent. No replacement signing path or private key export used.

Official quickstart recommends approximately 0.1 Arbitrum Sepolia test ETH for deployment gas, separate from funding batch poster/validator and validator stake. SDK candidate defaults include baseStake = 1 test WETH (stake token 0x980B62Da83eFf3D4576C647993b0c1D7faf17c73); this is capital for staking, not a measured consumed deployment fee. Do not lower challenge/stake parameters merely to avoid funding without reviewing protocol implications. Actual required stake and gas must be verified before use.

The preflight install reported 33 npm dependency audit findings (17 low, 6 moderate, 10 high). Read-only workflow uses no secrets and disables install scripts; this is not an audit of SDK security. Dependency findings require assessment before using software in a privileged signing environment.

## Exact generated candidate (not finalized, not deployed)

```json
{
  "candidateOnly": true,
  "chainId": 3333333,
  "config": {
    "anyTrustFastConfirmer": "0x0000000000000000000000000000000000000000",
    "bufferConfig": {
      "threshold": "4294967296",
      "max": "4294967296",
      "replenishRateInBasis": "500"
    },
    "dataCostEstimate": "0",
    "genesisAssertionState": {
      "globalState": {
        "bytes32Vals": [
          "0x0000000000000000000000000000000000000000000000000000000000000000",
          "0x0000000000000000000000000000000000000000000000000000000000000000"
        ],
        "u64Vals": [
          "0",
          "0"
        ]
      },
      "machineStatus": 1,
      "endHistoryRoot": "0x0000000000000000000000000000000000000000000000000000000000000000"
    },
    "genesisInboxCount": "0",
    "layerZeroBlockEdgeHeight": "67108864",
    "layerZeroBigStepEdgeHeight": "524288",
    "layerZeroSmallStepEdgeHeight": "8388608",
    "numBigStepLevel": 1,
    "wasmModuleRoot": "0xc2c02df561d4afaf9a1d6785f70098ec3874765c638e3cb6dbe8d3c83333e14c",
    "stakeToken": "0x980B62Da83eFf3D4576C647993b0c1D7faf17c73",
    "baseStake": "1000000000000000000",
    "miniStakeValues": [
      "0",
      "1",
      "1"
    ],
    "loserStakeEscrow": "0x064256591313eeb86a84a5cbcc4c6460791b96dd",
    "confirmPeriodBlocks": "150",
    "challengeGracePeriodBlocks": "14400",
    "minimumAssertionPeriod": "75",
    "validatorAfkBlocks": "201600",
    "sequencerInboxMaxTimeVariation": {
      "delayBlocks": "28800",
      "futureBlocks": "300",
      "delaySeconds": "345600",
      "futureSeconds": "3600"
    },
    "chainId": "3333333",
    "owner": "0x064256591313eeb86a84a5cbcc4c6460791b96dd",
    "chainConfig": "{\"chainId\":3333333,\"homesteadBlock\":0,\"daoForkBlock\":null,\"daoForkSupport\":true,\"eip150Block\":0,\"eip150Hash\":\"0x0000000000000000000000000000000000000000000000000000000000000000\",\"eip155Block\":0,\"eip158Block\":0,\"byzantiumBlock\":0,\"constantinopleBlock\":0,\"petersburgBlock\":0,\"istanbulBlock\":0,\"muirGlacierBlock\":0,\"berlinBlock\":0,\"londonBlock\":0,\"clique\":{\"period\":0,\"epoch\":0},\"arbitrum\":{\"EnableArbOS\":true,\"AllowDebugPrecompiles\":false,\"DataAvailabilityCommittee\":false,\"InitialArbOSVersion\":51,\"InitialChainOwner\":\"0x064256591313eeb86a84a5cbcc4c6460791b96dd\",\"GenesisBlockNum\":0,\"MaxCodeSize\":24576,\"MaxInitCodeSize\":49152}}"
  },
  "chainConfig": {
    "chainId": 3333333,
    "homesteadBlock": 0,
    "daoForkBlock": null,
    "daoForkSupport": true,
    "eip150Block": 0,
    "eip150Hash": "0x0000000000000000000000000000000000000000000000000000000000000000",
    "eip155Block": 0,
    "eip158Block": 0,
    "byzantiumBlock": 0,
    "constantinopleBlock": 0,
    "petersburgBlock": 0,
    "istanbulBlock": 0,
    "muirGlacierBlock": 0,
    "berlinBlock": 0,
    "londonBlock": 0,
    "clique": {
      "period": 0,
      "epoch": 0
    },
    "arbitrum": {
      "EnableArbOS": true,
      "AllowDebugPrecompiles": false,
      "DataAvailabilityCommittee": false,
      "InitialArbOSVersion": 51,
      "InitialChainOwner": "0x064256591313eeb86a84a5cbcc4c6460791b96dd",
      "GenesisBlockNum": 0,
      "MaxCodeSize": 24576,
      "MaxInitCodeSize": 49152
    }
  },
  "roleAddressesForEstimateOnly": {
    "owner": "0x064256591313eeb86a84a5cbcc4c6460791b96dd",
    "batchPoster": "0x064256591313eeb86a84a5cbcc4c6460791b96dd",
    "validator": "0x064256591313eeb86a84a5cbcc4c6460791b96dd"
  }
}
```

## Acceptance and evidence

[Workflow v11 run 46060825204](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46060825204) completed successfully for scoped read-only data collection. The failed unsigned estimate is explicitly recorded and is not deployment acceptance. [Evidence artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46060825204/artifacts/15227724310), SHA-256 d79148cdcf7bb421efe1a75b74de3def1515088a05e62af1cd570a715365e717; contains SDK dependency lockfile, parent observations, generated config and estimate failure.

## Remaining sequence

1. Confirm public chain IDs and actual owner/deployer, batch poster and validator addresses. No public development keys or unapproved role assignment.
2. Enable Arbitrum Sepolia in authorized blockchain tooling and verify signer availability and correct chain ID.
3. Fund selected deployment/operating addresses with faucet or bridged Sepolia test ETH; estimate exact creation transaction and stake capital requirements with the funded signer, verify canonical factory/version and compatible Nitro consensus release.
4. Prepare, simulate and submit the authorized exact creation transaction through blockchain tools. Verify receipt and rollup/core contract addresses; preserve immutable genesis/chain configuration and deployment block.
5. Generate the Nitro node configuration from verified receipt, keep credentials secure, run bounded startup, verify RPC and initial transactions, batch publication, validation and independent replay. Connect existing Cloudflare testnet edge to a verified authenticated origin when available.
6. Deploy and verify native token bridge; measure parent costs, retryable lifecycle and recovery, then qualify longer-lived eligible compute and private providers when user resumes that work.

No public L3 contract, public chain ID assignment, transaction, signer funding or new paid resources created in this preflight.

References:
- https://docs.arbitrum.io/launch-arbitrum-chain/quickstart/l3-rollup-from-scratch
- https://docs.arbitrum.io/launch-arbitrum-chain/deploy/canonical-factory-contracts
- https://github.com/OffchainLabs/arbitrum-chain-sdk/tree/v0.28.0
- https://arbitrum.faucet.dev/
- https://bridge.arbitrum.io/

## Funding recheck and updated ID — v12

[Run 46061921657](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46061921657) completed successfully for read-only collection. Revised testnet ID 33333333 was used in both chain configurations. Parent block 333232134, gas price 20000000 wei; existing signer balance increased to 0.01 Arbitrum Sepolia ETH (10000000000000000 wei). Both factory addresses and code sizes matched v11. Unsigned transaction preparation still returned insufficient funds; the exact deployment requirement is not established. Signing hub inventory rechecked and Arbitrum Sepolia remains absent. No transaction broadcast. [Evidence artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46061921657/artifacts/15228708707), SHA-256 b80bbf7214b2e23bb688543345a22d354bc0b12b8460e1c8835e3877b328d5d2. Original v11 evidence above remains historical. Repeating-seven alternatives were checked: IDs 7 through 77777777 are registered; 777777777 is absent from the checked registry. The selected repeating-three IDs are unchanged; user asked about alternatives, not to change the selection.
