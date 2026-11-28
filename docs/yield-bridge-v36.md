# CurveYield Chain — launch design v36

2026-11-28. User directive: remove public/permissionless sequencing from mainnet deployment. This amendment supersedes every public sequencing requirement in [v35](yield-bridge-v35.md), including the formerly controlling v24 sequencer policy. All unrelated v35 requirements remain controlling. [Active configuration v36](../bridge/config-v36.json).

## Mainnet sequencing

- Chain 7333 on Arbitrum One uses standard operator-authorized Nitro sequencing and native parent batch posting. No public operator admission, minimum sequencer bond, Symbiotic sequencer vault/delegation, Drand beacon, weighted election, 12-second leader slot, election epoch, election-related finality gate, elected-leader signature or sequencer slashing is required or deployed.
- Use the pinned upstream Nitro baseline without the experimental `nitro-election-*` patches. Retain the one-second maximum execution block rate, native delayed inbox/force inclusion, BoLD validator/assertion/challenge collateral, independent observer, and parent-chain publication and recovery. Public transaction access is not removed by private operator authorization. Operator addresses and hosting remain to be configured.
- Stop implementing and qualifying public sequencing. Existing commits, artifacts and past test results are historical, not launch requirements. No new election or Symbiotic/Quicknet qualification is required.
- Preserve approved CYD fee percentages (35% treasury / 35% permanent freezer / 10% operations / 20% sequencer rewards), separate parent-data reimbursement, and 0.5% fee on retained CYD staking exits. The 20% share is for the authorized sequencer rather than a public elected operator; its recipient and non-election-dependent settlement implementation remain open. Do not change economics or reintroduce an election dependency to implement fee distribution.

## Next work

Continue existing smart-contract assembly and yield-bearing bridge integration, followed by standard authorized Nitro node/bridge/validator qualification, production infrastructure and authorized deployment. Existing ETH testnet 7733 remains unchanged. No production transaction or deployment authorized by this change.
