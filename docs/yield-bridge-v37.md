# CurveYield Chain — launch design v37

2026-11-28. User-directed amendment to [v36](yield-bridge-v36.md) and its inherited requirements. [Active configuration v61](../bridge/config-v61.json).

## Post-deployment economics

Revenue allocation through a simple fee router, buy-and-freeze swap routing, actual CYD permanent freezer deployment and settlement, and cross-chain freezer reporting are deferred until after chain deployment. Swap routes and cross-chain reporting infrastructure do not yet exist. These features, their activation and their associated qualification are not launch gates.

Preserve the approved 35/35/10/20 execution revenue allocation, separate parent-data reimbursement, 0.5% staking-exit fee policy and existing wCYDx economics. Existing implementation and qualification evidence are retained. Do not select substitute recipients or redirect freezer allocations under this amendment; actual recipient configuration and freezer-dependent payouts are deferred, not cancelled.

The failed actual-CYD freezer finalization run remains historical evidence of an unresolved validator genesis-log lookup issue. Standard authorized sequencing, parent batch posting, ordinary canonical bridge withdrawals, independent recovery and core validator functionality remain in launch scope. Do not repeat a freezer-specific qualification as a prerequisite to deployment.

Arbitrum One continues advancing; disposable local workflow parent state is not preserved between runs. A wrong assertion block coordinate is not corrected by elapsed time alone.

No production transaction, new spending, test run or change in ownership is authorized by this amendment.
