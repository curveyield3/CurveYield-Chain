# Parent RPC efficiency and quota policy candidate

## Observations
- Owner confirmed all three configured private provider balances exhausted. Private reads remain suspended.
- Failed primary startup: 474 upstream call attempts, 7 cache hits, 0 coalesced reads; isolated standby candidate: 626 upstream calls, 144 reported errors, 2 cache hits, 0 coalesced reads. These are run-specific observed totals, not a full billing history.
- Existing per-envelope maximum is not a monthly cap. At one 20-CU call per second continuously, monthly estimated usage is 51.84M CU; actual cost is provider- and method-specific.
- Exact parent capability receipts: 51265595951, 51265809308, 51267324631. Tenderly, Nodies, Alchemy public, thirdweb public passed fixed historical parent count calls. Tenderly passed 5000-block filtered logs; thirdweb passed 128 and rejected 5000; Nodies/Alchemy rejected larger ranges. OnFinality throttled and was not admitted.

## Candidate behavior
- Every known capable public provider must incur two consecutive genuine provider failures for that request capability before private fallback may be considered. Success resets the corresponding failure streak; unsupported capabilities are excluded; a busy provider is not a failure. Public recovery is demand-driven after provider-directed/exponential cooldown rather than needless idle polling.
- Private reads are disabled pending restored allowance and a shared budget. Existing authorized write routing and fee/nonce checks remain unchanged; no new signing paths.
- Identical in-flight fixed-reference reads are coalesced without persistent storage of results from mutable or reorg-sensitive state. Existing cache validation remains intact.
- Method-level counts and failure streaks are recorded without request parameters, credentials, signed transactions, or response content.

## Shared budget before re-enabling private reads
1. Set one explicit billing-period allowance per provider account (not per key), including a reserved publication/validation allocation and safety headroom. Read current usage from provider dashboards or documented statistics API with independently authorized access; never treat HTTP access denial as a balance.
2. Use a single atomic budget reservation across node roles, covering every paid read attempt including unsuccessful calls and conservative response-size units. A retry must acquire its own reservation. Stop paid reads when no remaining budget or if shared budget verification is unavailable.
3. Persist the budget baseline, reservations and period identity durably across runner restarts, separately from canonical transaction journal. Valkey is coordination only; a reset must suspend private reads rather than reset the quota. Reconcile with confirmed provider usage; usage cannot silently roll back.
4. Record daily per-provider/per-method attempts, cost estimate, cache hits, coalesced calls, fallback reason, and provider dashboard usage when available. Archive only aggregate metadata.
5. Cache finalized immutable historical blocks/receipts only after canonical block and finality verification; no persistent caching of account nonces, balances, fee quotes, simulations, current state, pending, or signed transaction operations. Never bypass Nitro readiness or journal verification.
6. Rehearse duplicate simultaneous requests, two failures and recovery, method capability isolation, account-level competing reservations, restart/reset, quota exhaustion, no private access with healthy public service, and no duplicate writes. Gate production adoption on actual read-only native observer success and complete budget tests.

This candidate records implementation intent and existing evidence; the shared durable ledger and production adoption are not yet completed.
