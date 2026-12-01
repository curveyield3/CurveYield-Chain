# CurveYield DVN — Arbitrum → CurveYield data relay v1

Status: pathway design and live infrastructure checks completed; no contract deployment, signing or broadcast. Separate from the accepted native bridge launch sequence. Do not alter/requalify native Nitro contracts, existing bridge, or existing deployment receipts.

## Requested behavior

Mirror the return value of a specified Arbitrum contract read into a readable CurveYield contract. The CurveYield DVN must be required for acceptance. This is one-way data delivery, not token bridging. Initial source contract address, exact view function ABI/arguments and desired update cadence are pending owner inputs; do not substitute a token address or guess its ABI. No freshness threshold or fee markup is assumed.

## Observed deployment facts (2026-12-01)
- Source chain ID 42161, destination chain ID 7333, gas ETH and CYD respectively.
- Official Arbitrum LayerZero V2 Endpoint 0x1a44076050125825900e736c501f859c50fe728c returned eid() = 30110 and owner() = 0x9a3ce220d17a92dd4df9766cee48fdd0c448ba4f.
- CurveYield eth_getCode at that address returned 0x. No official CurveYield EID is established here.
- CurveYield rollup on Arbitrum: 0xac3ec15201a21feed4600424ffa36531ac29a9b0 (bridge/config-v100.json). Existing Worker dvn v1.0.14 was deployed in preceding development; it has discovery, receipt observation, unsigned candidate calldata and private RPC configuration, not a production signer or authorized DVN contracts.

## Transport selection
Reuse the unmodified LayerZero EndpointV2 and ULN302 architecture plus the smallest source/sink OApps, rather than reimplement verification. Inspect the actual supported EID, registered library and ownership configuration of the existing official Arbitrum Endpoint before assuming it can originate a private pathway. Upstream MessageLibManager requires registered libraries and library support for a selected EID; only the Endpoint owner can register a new library. If no permitted supported pathway exists, a CurveYield-controlled private EndpointV2 and SendUln302 on Arbitrum, and EndpointV2 plus ReceiveUln302 on CurveYield, are the independent route. Reuse compatible existing dependencies where verified. Confirm license applicability of the exact upstream revision before production deployment; do not present independent deployments as officially integrated. CYD is the EVM native gas currency, so assess standard payable EndpointV2 first; do not use EndpointV2Alt merely because the parent representation of CYD is ERC20. A private CurveYield EID and separate DVN verifier IDs must be selected and recorded before constructor encoding; never equate EVM chain ID with an official LayerZero EID.

## Minimal application behavior
1. Arbitrum source OApp: fixed/configured source contract and exact read calldata, independently verified against actual ABI. A payable publish operation reads via the actual view interface/staticcall, propagates read failure, and sends the ABI-encoded result together with source block number and timestamp through the configured Endpoint to the designated sink. Expose the required quote method. Never accept a caller-supplied replacement result. Keep source identity immutable for the initial feed if possible. Select typed or bytes payload after seeing actual ABI; do not introduce a feed registry unless requested.
2. CurveYield sink OApp: authenticate the local Endpoint and exact source EID and OApp peer using upstream OApp receiver. Persist latest delivered value and source block/timestamp; use the authenticated packet nonce or source ordering to prevent a delayed older message from overwriting a newer one (define same-block behavior). Expose a read getter with freshness metadata and an explicit initialized indication. No token custody, transfer, minting, staking or fee-sharing logic.
3. Configure matching send/receive libraries and ULN settings: CurveYield DVN as sole required DVN, zero optional DVNs, one signer/quorum one under the existing single-Worker design. Distinguish source DVN instance for assignment/fees from destination DVN instance for verification. Configure executor or compatible self-operated delivery; commitVerification and Endpoint lzReceive are separate from verification.
4. Worker: add private source/destination Endpoint identities keyed by chain ID + Endpoint address (not EID alone), scan only configured private source pathway, correlate actual source assignment with exact source packet, independently corroborate receipt and canonical source block, enforce the destination application's configured confirmations and explicit finality policy; decode exact source payload. Produce exact reference DVN execution hash/signature only after credential provisioning and authorized operation; never sign arbitrary submitted hashes. After DVN verifies, check individual instruction success, commit and deliver with original GUID/message, and verify sink readback. Deduplicate packet processing and persist failure/recovery using existing SQLite tables. No new Worker, Cron, or duplicate state system.

## Sequential implementation
A. Obtain target address, ABI/arguments, update cadence or manual publish preference; confirm exact upstream source pin, license and deployment dependencies. Verify existing official EID support or choose isolated private transport. Select signers and funded gas payer(s) without touching sequencer/batch poster keys.
B. Prepare minimal OApps and compatible deployment graph; compile using existing authorized GitHub path and qualify only the new scope as permitted. Do not rerun accepted native chain qualification.
C. Deploy/configure only required protocol, DVN and app components through Blockchain Operations Hub under applicable transaction approvals; verify all addresses, code, owners, roles, fees, peers and required DVN configuration.
D. Extend existing dvn Worker minimally, preserve its existing observations and monitoring; add assignment verification and delivery for this pathway. No production signing until explicit authorized credential/configuration is established.
E. Verify actual source read and successful publish, required DVN attestation, commit, delivery and CurveYield getter equality with source value and timestamp. A signed/verified receipt alone is not delivery. Check stale/replay behavior and no-bypass within authorized scope. Record actual receipt links and addresses. Do not claim production operation until this is observed.

## Primary upstream references
- https://github.com/LayerZero-Labs/LayerZero-v2/blob/main/packages/layerzero-v2/evm/protocol/contracts/MessageLibManager.sol
- https://github.com/LayerZero-Labs/LayerZero-v2/blob/main/packages/layerzero-v2/evm/messagelib/contracts/uln/dvn/DVN.sol
- https://github.com/LayerZero-Labs/LayerZero-v2/blob/main/packages/layerzero-v2/evm/messagelib/contracts/uln/uln302/ReceiveUln302.sol
- https://github.com/LayerZero-Labs/LayerZero-v2/blob/main/packages/layerzero-v2/evm/oapp/contracts/oapp/OApp.sol

Trust assumption: the initial one-of-one CurveYield DVN signer can attest false data if compromised; RPC diversity does not remove this trust. The source contract must be the authoritative source and the sink value is a snapshot, not an instantaneous cross-chain call. Official onboarding remains deferred.
