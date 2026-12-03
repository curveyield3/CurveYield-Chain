# Fraxtal CYD/CYDx extension v1

This is an unsigned deployment and configuration script, not an instruction to redeploy the existing canonical system. Reuse existing canonical CYD and CurveYield CYDx, Arbitrum CYDx, native reverse gateways, Burner, V9 reporters, MegaFreezer and existing Base infrastructure. Existing Arbitrum reporter delegate is the connected administrator, not its CYDx governance Safe. The manifest pins the existing addresses and both official ULN302 libraries, verified in prior on-chain reads. Google Cloud is replaced by Nethermind only on Fraxtal; LayerZero Labs, Deutsche Telekom, Nethermind and CurveYield are all required, with explicitly empty optional DVNs.

The existing CYD OFT pair is reused. CYDx has transfer taxes and an immutable mint/burn gateway, so use native OApp transport with full uint256 share precision and actual balance deltas. This avoids the default OFT adapter's lossless-transfer assumption and six-decimal dust, especially for the Burner. The Fraxtal gateway creates the existing unchanged CurveYieldXTokenExternal implementation with itself as immutable gateway; no independent vault accounting. The accepted V7 SidechainFreezerV4 creation bytecode is read from the existing bundle and SHA-256 verified. New Fraxtal Burner uses the same permissionless batch model; its destination is the existing Arbitrum Burner. It requires full receipt, so if future Arbitrum taxes would reduce that receipt, use the existing paid timed exemption via prepareBurnExemption() and retry delivery during the active window. A failed delivery remains retryable; no duplicate burn. Normal CYDx bridging sends the measured net lock, burns the actual source share amount, and checks actual destination minimum. Neither ordinary bridge custody nor pending burn balances are frozen balances. The two-word report carries actual CYD and raw CYDx share balances. V9 converts at canonical PPS; no change to its ABI. No additional share accounting or token authority introduced.

## Running the script

Use the GitHub-built contracts/out-modern artifacts for the new code and existing v7 freezer bundle. Set LZ_ARB_RPC and LZ_FRAX_RPC in the execution environment if required. The script emits one unsigned creation transaction at a time. Submit via the appropriate authorized signer, then add the successful transaction hash to the input's receipts map under its step name and rerun. It validates sender, full initcode and receipt before using each address. Existing transactions are never replayed by the script. Do not edit receipts or deployment inputs mid-sequence. Fee fields and signer selection are supplied by the external signer; no private keys are accepted.

Input shape (values marked null must be selected before execution; fee quantities are integer native wei, not floating point):
```json
{
  "chains": {
    "arbitrum": {"deployer":null,"verifier":null,"confirmations":null,"dvnFeeWei":null,"executorFeeWei":null,"maxMessageSize":null},
    "fraxtal": {"owner":null,"deployer":null,"verifier":null,"confirmations":null,"dvnFeeWei":null,"executorFeeWei":null,"maxMessageSize":null}
  },
  "requestFeeWei":null,
  "requestDelay":120,
  "requestDuration":180,
  "receipts":{},
  "reportOptions":null,
  "reportPayer":null
}
```
The Arbitrum owner is the existing governance Safe. Fraxtal owner and verifier/fee/finality settings must be explicit. Native FRAX pays Fraxtal messaging fees; do not copy the ETH-denominated exemption fee. Tax rates start at the reused token's default zero, preserving any subsequent rates on configuration; recipients are the Fraxtal Freezer and Burner.

1. `python3 bridge/deploy-fraxtal-cydx-v1.py input.json deploy` until all creation receipts are confirmed.
2. `configure` generates exact unsigned library and ULN configurations (source/destination confirmation requirements, local sorted four DVNs, explicit NIL optional count 255, executor) plus token recipients and request terms. Execute using named owners/delegate. Repeat readback until no configuration transactions remain.
3. `activate` emits peer calls only after exact stored and effective configuration readback. Reporter peer is last; existing V9 publication may be temporarily unavailable until first report. `verify` reads back both token routes and one-way freezer report route. It does not claim real delivery.
4. `report` quotes and generates the initial Fraxtal report transaction, using supplied Type-3 executor options and payer. Confirm actual destination SnapshotAccepted event and use existing Arbitrum reporter publish(gasLimit,maxFeePerGas) with the existing CYD-funded retryable flow. Verify receipt and canonical child nonce before declaring the aggregate updated. Future reports are absolute replacements, not additive deltas.
5. Configure the existing DVN Worker for route 30110/30255 and these precise app pairs, corroborating source receipt and finality before submitting attest(), then native commit/delivery. Worker signing, fee settlement, FRAX gas funding, and real provider delivery are not enabled by this script. No new Worker or bypass route. Do not open deposits until the live DVN and executor service is operational and first report is delivered.

The full-precision CYDx message is intentionally not the OFT wire format; integrate the gateway's quoteShares/sendShares API rather than calling OFT on CYDx. CYD remains standard OFT. Source verification after public deployment must use exact compiled source and constructor arguments, including the nested external CYDx creation; no public-chain deployment is performed here.

## Verified qualification

Exact build and actual deployment-script qualification: [GitHub run 47010292627](https://github.com/curveyield3/CurveYield-Chain/actions/runs/47010292627), revision `024a11a9b4520d25c50dce3b0ae0e9382ef4d85d`, job 143926080794, successful 2026-12-03 01:19 UTC. [Artifact 15673044763](https://github.com/curveyield3/CurveYield-Chain/actions/runs/47010292627/artifacts/15673044763), SHA256 `3f301893aa45e9f310891eea7120f574e8096a66d92dd06e6f307cdd1e08f65e`. Solc 0.8.25, Cancun, viaIR, optimizer runs 1. Reproduced accepted v7 CYDx external token and SidechainFreezerV4 creation bytecode exactly. Runtime/creation bytes: CYDx gateway 5712/12635, Burner 1564/1704, report sender 1611/1939, DVN 2184/2725, executor 1340/1735, CYD OFT adapter 9432/10149, OFT 10940/12174. One integrated functional test passed, zero failed/skipped; actual planner deployed 11 top-level instances plus nested CYDx on isolated Arbitrum and Fraxtal Anvil forks, verified all creation receipts, executed configuration and activation, and confirmed no remaining configuration/activation calls and 12 addresses. External DVN attestations simulated by impersonation; no live production messages, report submission through the script, or production publish performed. The first qualification run failed on a malformed Telekom address (corrected against official directory and live fee read); the second failed on fixture prank being consumed by tax-recipient getters (corrected fixture only). Subsequent runs passed. All observed runs reached terminal state in under ten minutes. No mainnet writes, active Worker changes or production activation. Explicit production fee, signer, owner and confirmation inputs remain to be set; existing Worker must be extended and operational before live delivery.
