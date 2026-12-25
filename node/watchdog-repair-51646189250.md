# Watchdog handoff repair — 51646189250

Status: candidate isolated from live branch; no restart or publication forced.

Observed: Slot B 51646189250 expired during Graceful Nitro shutdown at a 1.2419328689575195-second watchdog. The loaded profile from 51535560135 recorded an activation shutdown of 0.3104832172393799 seconds in a different lifecycle context. The incumbent's first successor 51690196031 expired after a 248.054-second incumbent-terminal wait derived from a 124.027-second earlier observation. Slot B publication was skipped. Successor 51691030747 later emitted a durable active receipt, reporting chain 7333 and 98 journal entries; public RPC responded at block 160.

Repair: 4x existing sub-60-second watchdog budgets, without modifying polling sleep durations. Distinguish canonical live shutdown from startup observer shutdown; the existing Docker stop/inspect/remove timeout budget (75+8+8) remains bounded at 95 seconds, and archive work has its own 240-second fallback. Separate the external incumbent-terminal wait from processing latency, bounding it by the existing dispatch-to-job-deadline window of 35 minutes. No change to the clean-stop, archive inspection, writer authority, nonce or release validations. Current healthy node stays on its original revision; changing the live branch ref mid-run would violate the existing exact-revision successor gate.

Verification: Python compilation succeeded. Six deterministic local tests passed: sub-minute budgets for configured stages in both modes, historic shutdown collision, external wait budget, archive bound, clean-stop failure refusal, and shutdown/archive stage separation. No production invocation or live validation. Code commit 5458eabb3d1a014a9587be0cd2403fe662ff6504; all three files verified by exact connector readback.

Release requirement: independently confirm safe controlled cutover with canonical durable state and same-revision handoff plan before changing the active branch or launching the repaired workflow. Preserve single writer and do not force publication.
