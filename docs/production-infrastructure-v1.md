# Production infrastructure v1

2026-11-28. Mainnet 7333 on Arbitrum One (42161). Private authorized sequencing and validation; public transaction RPC. No new disposable-parent qualification. No live host or mainnet deployed yet.

## Runtime preparation

Reuse the official pinned Nitro image already used by node/Dockerfile, existing eRPC parent router in docs/parent-rpc-v2.yaml, and existing Cloudflare RPC Worker rpc/worker-v1.mjs. No second RPC adapter or custom validator mechanism. New [mainnet-private-v1.json](../node/mainnet-private-v1.json) is necessary because the existing node configurations embed Sepolia testnet 7733 or its retired deployment. It is a launch configuration overlay, not a live configuration. It requires the actual SDK deployment-generated chain-info JSON and persistent disk, and deliberately does not contain fixture addresses or credentials. Both batch posting and staking are initially disabled until actual signers, authorization and funding are configured. Enable them for actual startup; use MakeNodes strategy and normal BoLD validation/challenge behavior. No unsafe test-only validation shortcuts. The one-sequencer coordinator override is inherited from the single-instance architecture, not a multi-sequencer design. This overlay has not been executed.

Mount deployment-generated chain info read-only at /etc/curveyield/chain-info.json and persistent storage at /var/lib/curveyield/nitro. Run the existing eRPC configuration locally, using actual eligible parent RPC credentials only when available; Arbitrum One public fallbacks exist. Do not expose private signing, administrative or validator interfaces. Configure actual signer credentials via host secret management, not repo files. Prefer the existing external-signer pattern where supported, with separate funded authorized signers. Use the existing Cloudflare authenticated origin route pattern, not a new proxy system. rpc.curveyield.org remains planned until actual origin/route setup. Monitor actual assertions, batches, storage, memory, and host restarts after provisioning.

## Hosting

Existing user constraints: continuous free persistent general-purpose server, no credit card, no expiring trial, no new subscription, blockchain permitted, Google Compute Engine and Oracle excluded, no self-hosting. No eligible account, allocated VM, or provisioning connector was verified. Render and Koyeb free tiers lack required persistent storage. FreeVPS.org has a 1GB community tier, but requires three-month forum membership, 50 substantive posts and 25 thanks, and availability and individual sponsor AUP are not verified for this user. Openworld free tier requires periodic renewal and has not been demonstrated sufficient. Do not treat either as an allocated production host. Historical idle fixture measurements are not production sizing, particularly for full private BoLD validation. No paid resource provisioned.

## Real-chain dependencies

1. Actual eligible persistent host and authorized access; adequate capacity for sequencer, private validator, RPC routing and durable state. No requirement to provision a separate host merely for public validator participation.
2. Actual Arbitrum One rollup, chain info, approved deployment parameters, signer and bond funding. Private validator admission uses upstream allowlist with disableValidatorWhitelist=false and validatorAfkBlocks=0; verify deployed values. Preserve normal challenge and confirmation logic; a lost private validator may stall confirmations.
3. Install existing runtime, persistent disk and parent routing; enable authorized batch poster and private validator; verify actual chain identity, batch/confirmation progress and recoverability.
4. Attach existing Cloudflare edge to authenticated live RPC origin; verify actual public endpoint. No origin is claimed before this.

No new workflow, qualification run, production transaction or spending occurred in this infrastructure preparation.
