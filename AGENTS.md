# CurveYield-Chain agent continuation instructions

Start with [launch handoff v1](docs/launch-handoff-v1.md) and [current configuration v75](bridge/config-v75.json). The owner explicitly requested preservation of accepted work and continuation from the first unfinished step rather than repeated qualification.

- Treat the handoff's accepted-scope ledger, source pins, artifact hashes, successful run IDs and actual receipts as durable project state. Historical documents and old pending labels are evidence, not fresh tasks. Newer explicit owner instructions supersede older decisions.
- Reuse the accepted contract package or exact retained source archives. No recompilation, extra simulations, tests, new qualification gates, or wholesale redesign merely because a new agent/session begins. Tests require explicit permission or an existing campaign requirement. An observed incompatibility calls for a scoped repair, not reopening all accepted work.
- Mainnet 7333 on Arbitrum One; no public sequencing/election/Drand/Symbiotic integration. Private standard Nitro validation remains. Testnet handoff already passed. Permanent hosting and freezer-dependent economics deferred; no invented recipients.
- Resume the remaining real work in handoff section 4. Do not imply prepared source or unsigned data is a deployed/qualified production system. Do not sign or broadcast without required authorization.
- After changes verify authoritative state and advance the versioned handoff/config pointers, preserving original evidence. Do not create redundant ledgers or workflows. Report concrete blockers and the exact remaining dependency.
