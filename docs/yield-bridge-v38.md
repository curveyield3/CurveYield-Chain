# CurveYield Chain — launch design v38

2026-11-28. User-directed amendment to [v37](yield-bridge-v37.md). Active [configuration v62](../bridge/config-v62.json).

## Private validation and direct production work

Use the pinned standard BoLD rollup with its existing validator allowlist, disableValidatorWhitelist=false, designated private validator address(es), and validatorAfkBlocks=0 to keep admission private during ordinary operation. Retain upstream challenge, confirmation and canonical withdrawal semantics, including upstream chain-ID fork behavior. No public validator admission, public validator integration qualification or further disposable-parent qualification is a launch requirement. Preserve all previous evidence and failure diagnostics, without representing unverified functionality as passed. Private validators remain active assertion producers; disabling permissionless admission does not resolve a validator runtime fault. Loss of all authorized validators may stall confirmations; recover or replace through authorized administration. No changes to user transaction access or rollup data availability.

Proceed immediately with production infrastructure, then real Arbitrum One deployment and operational verification. Retain the previously approved post-deployment economics deferrals. No new spending or production transactions authorized here. No existing testnet changes.
