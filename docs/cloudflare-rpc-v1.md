# Phase 0.0.8 — Permanent Cloudflare RPC endpoint (v1)

Recorded 2026-11-27. User explicitly deferred authenticated parent RPC account configuration and requested the next phase. This defers, not completes, remaining stage 0.0.7 qualifications.

## Deployed edge

- Public testnet endpoint: https://testnet-rpc.curveyield.org/
- Health endpoint: https://testnet-rpc.curveyield.org/health
- Worker: curveyield-chain-rpc, compatibility date 2026-11-27.
- [Version-controlled source](../rpc/worker-v1.mjs), Git blob aa1ed83e57b0833e703ebcc756573e6ba75db45e, commit cf4673cc4da64c8d4ec3e5779ac3adfbde9db0f4. Cloudflare returned exact matching source.
- Cloudflare deployment 212e06c8-f70f-43ab-b8dc-35d4b3e67283, version d5799472-b7fe-4f6d-aceb-07e65a26d325, 100% traffic.
- DNS: proxied AAAA 100::, automatic TTL; record 8fa1da43caea0642853c377ee6a90a72. This is Cloudflare's documented originless placeholder, not a Nitro server address.
- Route: testnet-rpc.curveyield.org/* → curveyield-chain-rpc, 834c856a3b4a4e91881dab31c7a4d4a2.
- No Worker secrets installed; no active Nitro origin. No public chain ID asserted.
- Mainnet hostname rpc.curveyield.org not created; reserved in the design until public chain parameters are decided. No unrelated Worker, DNS or route modified.

Sources: [Cloudflare Workers best practices](https://developers.cloudflare.com/workers/best-practices/workers-best-practices/), [secrets](https://developers.cloudflare.com/workers/configuration/secrets/), [limits](https://developers.cloudflare.com/workers/platform/limits/).

## Adapter behavior

Origin-optional module. Health is unavailable until a configured HTTPS origin returns the expected chain ID. Standard public Ethereum JSON-RPC methods supported by the candidate forwarding path, including signed raw transaction submission; no signer or private keys, no debug/admin methods, no automatic broadcast retry, no caching, no scheduled job, no storage. Supports batch IDs, CORS, 1 MiB request limit and 12-second timeout per origin call. Origin credentials are not forwarded from public clients; origin responses are checked and errors sanitized. All these are implementation choices for v1, subject to qualification with a real origin; origin forwarding, wrong-chain rejection, signed transaction handling and large responses have not yet been tested against Nitro. The chain-ID check is not proof of head freshness or full readiness; qualify further before describing service as live.

Future secret binding TESTNET_ORIGIN is a JSON object containing url (HTTPS), chainId (expected hexadecimal public testnet ID), accessClientId and accessClientSecret (Cloudflare Access service credentials). MAINNET_ORIGIN uses the corresponding mainnet configuration. No actual credentials or origin provisioned. The proposed authenticated Cloudflare Tunnel/origin still requires an eligible host and access policy; do not expose admin interfaces. Do not reuse publicly known Litro development keys. Configure secrets via authorized secret management, not commits or logs. No private parent RPC credentials are required for the offline endpoint.

## Verified public smoke test

[Workflow v10 run 46060190220](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46060190220) completed successfully. Existing benchmark workflow extended with a bounded edge profile. Prior profiles retained as manual options.

| Check | Observed result |
|---|---|
| HTTPS GET /health | HTTP 503; service curveyield-l3-rpc, version 1, network testnet, status unavailable, chainId null |
| POST eth_chainId | HTTP 503; JSON-RPC error -32002; original ID 1; no fake result; no-store |
| Non-public debug_traceTransaction | JSON-RPC -32601 |
| Batch eth_blockNumber / net_version | HTTP 503; both errors -32002; IDs 7 and 8 preserved |
| OPTIONS CORS | HTTP 204; wildcard origin |

[Evidence artifact](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46060190220/artifacts/15228955703), SHA-256 5c7356a968e59e70c5228ceae0fca64ce49b6b3c94f7e89474ee66ded2c45441, 14-day retention. Direct web retrieval and local container DNS lookup failed; independent GitHub runner verified actual HTTPS responses. Cloudflare control plane read-back verified deployment, route, DNS and absent secrets.

## Remaining work

Permanent testnet edge is deployed and offline behavior accepted. Live origin transport, chain identity, forward/read/write behavior and public chain recovery remain open and must be qualified with an actual public testnet. Public chain IDs, genesis and rollup parameters still need selection, testnet funds and signer configuration, and suitable node hosting. No public chain deployed, no paid resources activated, no on-chain transactions; $0 reported incremental expenditure, not a billing audit. Workers request usage is shared at account level (Free plan nominal 100,000/day); actual account plan and usage must be checked before any public traffic commitment.

Next: plan and qualify public Arbitrum Sepolia L3 deployment. Authenticated parent RPC setup remains explicitly deferred by user.
