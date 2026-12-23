# Native HA cutover candidate — 2026-12-23

Status: candidate, **not production activated**. Current legacy primary is healthy.
No new parent-chain signer, funding, fee policy, or journal authority scope is approved here.

## Verified prerequisites
- Existing coordinator TLS access from both repositories: 51359197315 and 51359182339.
- Primary-first priority list initialized only when vacant, no chosen leader or marker: 51366343269.
- Dedicated backup origin and restricted Access policy, connector verified: 51361419629.
- Backup authenticated canonical journal checkout (read-only preflight): 51362325203.
- Candidate native role/health, journal tenure, absent-primary enrollment, forward catch-up, own backup checkpoint, routing and retry tests passed offline.
- Native demo role transition passed 51291176809; repaired synthetic transfer continuity run 51365715778 is pending.

## Ordered activation
1. Qualify actual synthetic transaction continuity across backup promotion and primary return. Do not treat health-only readiness or setup success as transaction proof.
2. Check current primary workflow, public RPC, canonical published parent checkpoint and authoritative journal head. Confirm no independent active backup. Verify exact candidate commit and control plane configuration.
3. Choose a deliberate, authorized maintenance window for initial legacy-primary to native migration. Preserve the exact old journal and verified published checkpoint. Do not modify the running incumbent's revision in place, and do not start a second uncoordinated sequencer.
4. Start a coordinated primary only after the old uncoordinated incumbent is terminated through its established safe recovery process. The native coordinator's existing priority list must remain exact. Preserve parent identity/release and journal reconciliation checks; open public writes only once native primary is chosen and journal is reconciled. Establish durable native pair enrollment proof.
5. Start the **bounded** backup candidate using its own independently qualified checkpoint, native catch-up and the same authoritative journal. After initial pair enrollment, primary liveness alone is not a startup requirement. Native chosen state gates writes; never reuse a stale journal checkout for new tenure.
6. Verify backup tunnel, chain identity, native standby state and journal/choice health. The backup cannot sign or post parent batches. The primary's existing publication/validator roles and fee caps remain separate.
7. Only after both candidate runtimes are verified, consider activating the private Worker routing candidate. It must select exactly one authenticated, native-chosen, reconciled origin and never retry uncertain writes across nodes. A chosen-status race must fail closed locally.
8. Qualify planned backup rollover: preserve its own qualified published snapshot, verify exact source/receipt on new runner, use native parent catch-up, and serialize backup runner transitions. The five-minute candidate is not a permanent deployment; extend/automate only after the live candidate proves correct.
9. Record actual coordinated takeover, handback, state and journal continuity and duration before reporting full production readiness.

## Rollback
Do not revert to a legacy independent primary while a native-elected backup is active or can automatically start. First retire or fence backup and reconcile durable journal, preserve verified canonical state, restore primary-only routing, then use the approved controlled recovery process. Keep rollback evidence. Never overwrite or manually force the native chosen key to make an unhealthy or unqualified node appear ready.

## Remaining acceptance
Actual native pair enrollment, live coordinated primary activation, backup live qualification, role-aware Worker activation, durable recurring backup rollover, and controlled active-transaction continuity remain outstanding. The existing healthy production node is not interrupted merely to test.
