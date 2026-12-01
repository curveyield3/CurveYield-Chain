# CurveYield freezer data relay v7 — Arbitrum aggregation and native Orbit delivery

Supersedes v6's direct LayerZero-to-CurveYield architecture. The existing MegaFreezerV7 and SidechainFreezerV2 sources are unchanged. No private LayerZero endpoints, ULN libraries or fee infrastructure are required for CurveYield.

## Contracts and configuration

1. Deploy SidechainFreezerV2 on Arbitrum using the actual canonical CYD token (0xcd01ee483a91177dfd70e4feea4f9dfe150f3078) and verified local wCYDx vault.
2. Deploy ArbitrumFreezerReporterV7 with the existing official Arbitrum EndpointV2 (0x1a44076050125825900e736c501f859c50fe728c, EID 30110), administrator and local freezer.
3. Deploy CurveYieldFreezerReporterV7 on chain 7333 with the Arbitrum reporter address; the child authenticates the modulo-2**160 native Nitro alias.
4. On Arbitrum setChildReceiver(child). On CurveYield configure MegaFreezerV7.setMessagingContract(child). Use the actual local wrapped native token and verified local wCYDx deployment when configuring MegaFreezer. Do not presume undeployed token addresses.
5. For each additional supported source chain, use SidechainFreezerV2 and the existing FreezerReportSenderV6 configured for EID 30110 and the Arbitrum reporter. Call sendReport(false, options); configure its source peer and explicit send/receive ULN configurations with the designated CurveYield DVN, no optional DVNs. The DVN signer and actual assigned-verification workflow must be operational before relying on remote reports.
6. Approve the Arbitrum reporter to spend canonical CYD for a measured child gas deposit; call publish(gasLimit,maxFeePerGas). The existing ERC20Inbox (0xdE4d823525352007E64B9388d4b88Bc1cFbbA8bc) uses CYD, zero submission fee and zero child call value. The caller pays the exact gas deposit and is the refund beneficiary. Record actual ticket and redemption receipts, verify child lastNonce and both getters, and compare MegaFreezer stats. Never repeat a successful transaction merely because the frontend loses state.

The parent reporter retains the two remote running totals and per-peer nonce tracking; the local freezer is read directly. Canonical supply is read from original CYD.totalSupply() at publication. A configured missing report prevents aggregate publication. The child accepts only its immutable aliased parent, atomically replaces the three quantities, and ignores older/equal publication nonces. MegaFreezer still performs the final local plus non-CurveYield total calculation. There is no separate supply message, manual value injection, extra freshness policy, or LayerZero deployment on CurveYield.

## Verified build and qualification

- Source: contracts/src/FreezerReporterV7.sol, blob 21cfbe8ccec3aaa174a0ce5beab7ef8a3927fd19.
- Test: contracts/test/FreezerReporterOrbitQualificationV1.t.sol, blob ca586d3e0354a01aae3ae9d93ff5ff72f565b5b9.
- Exact build revision 1d79cd3841a6621f4a70ceed8b8bc4f3adef5f59; GitHub run 46708237347, job 142860247113 passed on 2026-12-01 at 17:53 UTC. First run 46707929622 compiled production code but failed on the test fixture checksum; only the fixture address casing was corrected.
- Solc 0.8.25, Cancun, viaIR, optimizer runs 1000, LayerZero pin 9c741e7f9790639537b1710a203bcdfd73b0b9ac, OpenZeppelin pin dbb6104ce834628e473d2173bbc9d47f81a9eec3.
- Runtime/creation sizes: ArbitrumFreezerReporterV7 3380/3721 bytes; CurveYieldFreezerReporterV7 499/675 bytes.
- Artifact 15519217230, SHA256 3f8058057d913c8740494f8d815a5178b84c86445e789091626332b7c00f8005.
- One integrated test passed; 0 failed/skipped. Exercises canonical CYD, deployed LayerZero Endpoint verification/dispatch with a simulated authorized library caller, actual deployed Orbit Inbox and bridge CYD funding and exact emitted retryable payload, separate CurveYield RPC fork with simulated native aliased delivery, out-of-order rejection/no-op, peer replacement/removal, missing reports, administrator permissions, and MegaFreezer stats. Uses a fork-local wCYDx fixture on Arbitrum and does not assume production wCYDx on CurveYield.
- This qualifies the tested application and real Inbox submission behavior, not end-to-end actual Nitro ticket redemption or a live remote DVN attestation; those remain unverified. No production transaction broadcast. The build completed before the 10-minute observation interval. Lint flags payable LayerZero receive/no ETH recovery (use zero destination value), intentional clearing of childReceiver with zero (publish rejects unset), and post-call publication event (ticket return needed; calls are to canonical CYD and fixed Inbox). These are not compiler failures.

The earlier private LayerZero infrastructure build is historical non-production evidence only, not part of the active deployment plan. Hub wallet integration and actual on-chain configuration remain pending.
