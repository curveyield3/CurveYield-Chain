# Parent RPC and Cloudflare architecture (v1)

Status: planning only, 2026-11-27. No router or new Cloudflare endpoint deployed.

## Parent RPC

BlockPI is the preferred upstream for Arbitrum One (42161) and Arbitrum Sepolia (421614). Use the user's existing freemium RPC accounts as needed; no new paid subscriptions. Prioritize effective method-level request capacity, not nominal RU/CU equivalence. Earlier pricing discussion reported BlockPI 50M RU/month and Alchemy 30M CU/month, plus BlockPI pay-as-you-go pricing of $0.20/M RU; these historical figures are not guaranteed current and must be verified with each account's actual plan. The user has explicitly preferred BlockPI over Alchemy; Alchemy may serve only as an optional existing fallback.

Prior read-only inspection of the existing blockchain operations hub found one healthy Arbitrum One provider (reported chain ID 42161, latency 87 ms); private managed dRPC endpoints were installed for Ethereum, Base and Katana, not Arbitrum. This is not evidence of current provider inventory or credentials. Reuse existing eligible endpoints, not new subscriptions.

Nitro's documented parent execution RPC connection exposes a single URL, with retry and timeout behavior; native sequencer feed failover is a different mechanism. If native capabilities do not meet the multi-provider need, qualify [eRPC](https://github.com/erpc/erpc) as the minimal private routing layer. A prior untested configuration is preserved in [parent-rpc-v1.yaml](parent-rpc-v1.yaml). Do not treat it as production-ready: verify the pinned router version and schema, priority selection, failover, method compatibility and rate-budget handling first. Run it on loopback or private networking; never publish parent provider credentials. Store real endpoint URLs in secret-backed configuration, not repository files or logs.

Qualification criteria:
- Confirm correct parent chain ID, fresh and consistent heads, historical block/receipt/log availability, and parent calldata access.
- Observe the actual Nitro request mix, methods, request-unit consumption, idle and replay traffic, latency, 429 handling and provider quotas.
- Test bounded failover on provider errors or lag, response validation, and routing to suitable historical-data providers.
- For signed parent transaction submissions, preserve transaction identity across retries; verify receipt and nonce before interpreting timeout or failure. Do not automatically generate replacement transactions on ambiguous responses.
- Measure router memory/CPU separately; earlier target <64 MiB and <0.05 vCPU idle is an experimental target, not a result.
- Prefer simple existing mechanisms over custom quota trackers, caches or redundant services. Add additional features only when observed requirements justify them.

## Permanent public L3 RPC

Proposed names (not created):
- rpc.curveyield.org — mainnet L3 public RPC.
- testnet-rpc.curveyield.org — public testnet L3 RPC.
- chain.curveyield.org — optional chain status/interface.
- bridge.curveyield.org — optional bridge interface.

Earlier read-only Cloudflare inventory confirmed active free zones curveyield.org and curveyield.com; no existing rpc.curveyield.org route was found at that time. Recheck DNS and Workers before changes. Existing Cloudflare account limits are shared with other projects; historical free allowance was 100,000 Worker requests/day and 10 GB R2 storage, subject to current plan terms. No R2 usage is required by the local replay experiment.

Minimal proposed architecture: stable Cloudflare Worker → authenticated/private origin (e.g. named Cloudflare Tunnel on eligible compute) → active Nitro L3. The public RPC adapter is distinct from the private upstream parent router. No public exposure of admin/debug APIs, signing keys or parent endpoints. Validate origin readiness and expected chain identity before routing. For inactive origins return clear unavailable errors; never report stale current state as live or accept a transaction that was not submitted successfully. Cache immutable finalized historical data only when verified safe; do not cache latest-state calls or transaction submission. Static chain ID/net_version may be served only after public chain parameters are finalized and correctly bound. Rate limits and health checks should be minimal and justified. No external database, R2 snapshot store or Durable Object is currently required.

## Deployment dependencies

Public chain IDs are not finalized; local 333333 conflicts with a registered testnet. Public parent endpoint credentials are not yet configured for this project. Need eligible origin hosting, verified chain genesis/deploy information, safe signer configuration, and appropriate production validator/dispute handling. Do not claim the endpoint is live before actual DNS, routing and RPC verification. Testnet first; mainnet deployments and costs are not yet authorized or measured.

Related: [master plan](master-plan-v1.md), [research](research-v1.md), [benchmarks](benchmarks-v1.md).
