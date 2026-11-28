# Phase 1 contract assembly v1

Candidate source assembly for design v24; not a qualified or deployed release.

- CYD: minimal OpenZeppelin ERC20Capped + Ownable composition, v5.0.2 (dbb6104ce834628e473d2173bbc9d47f81a9eec3). One billion fixed cap; owner-only mint, no public burn, zero initial issuance; final owner supplied at deployment. Native OpenZeppelin accounting and authorization are reused. No unchanged concrete configured contract from that library meets the required mintable/capped combination; this is a minimal composition, not a rewritten token. Exact derived implementation has no separate production or audit record.
- wCYD: WETH9 source from gnosis/canonical-weth commit 0dd1ea3e295eef916d0c6223ec63141137d22d67 with metadata only changed and modification notice; GPL-3.0-or-later preserved in full. Canonical Ethereum WETH9 production reference 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2; exact deployed bytecode parity not claimed. Legacy withdraw stipend semantics retained.
- wCYDx: existing CurveYieldXToken.sol recovered from user Library, original 14,731-byte source, unchanged. Existing ERC4626, route and paid delayed exemption methods retained. Underlying constructor expects wCYD ERC20 metadata. Deployment owner/fees/delay and duration remain configurable; no values invented. Check Nitro BLOCKNUMBER semantics before qualification of block-based exemptions.
- Pricer: unmodified Nitro contracts v3.2.0 pinned at 2695e7b3e3f460531e2b77fed48a60561c54d90e. Compile with original dependency context (OZ 4.7.3) and actual ISequencerInbox.IFeeTokenPricer. Constructor owner is deployer; transfer to intended owner later. No initial exchange rate assumed.
- Quicknet, Symbiotic and bridge: preserve existing source pins and original deployment contracts. Compile in isolated upstream contexts. Quicknet uses a Prague-compatible compiler target rather than Osaka default, because selected Nitro requires EIP-2537 compatibility without assuming Osaka opcodes. Symbiotic original Cancun build. Bridge uses original Hardhat build with lockfile and its declared Nitro 1.1.1 dependency; actual Nitro 3.2.0 counterpart compatibility still requires direct integration qualification.

## Compilation route

The existing Nitro benchmark workflow has no Solidity compilation job. Add a narrowly scoped phase1-contracts profile to the same workflow, without creating a new workflow or triggering unrelated testnet jobs on Phase 1 commits. Use exact checkout revision and source pins, separate compiler/dependency contexts and upload build logs, ABIs and bytecode artifacts. No tests are executed by this compile profile. Full scoped functional qualification is still required before delivery as qualified.

## Remaining Phase 1 dependency

Exact 70/10/20 reward attribution depends on canonical producing-sequencer identity and native execution-fee accounting. A generic fixed-recipient splitter would not satisfy the accepted design. No placeholder reward contract, arbitrary privileged reporter or duplicate accounting added. Resolve the interface with Phase 2 canonical enforcement; do not claim this component implemented. Symbiotic configuration and bridge deployment wiring remain to be qualified, with final addresses/roles and initial issuance/rate still unset. Compilation is not proof of ABI compatibility or security. The existing ETH testnet remains unchanged.

Build status: candidate committed; workflow evidence must be verified before marking any item compiled.
