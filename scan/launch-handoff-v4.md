# CurveYield Scan — deployment handoff v4

Date: 2026-12-01. This supplements v3; existing index, wallet read/write behavior and deployment evidence are preserved.

## Production

Scanner v11 (version 88ee5e68-ffb9-4e4c-8cc6-76b071cabf1e, deployment c0f9ae0e-6c8d-4082-b066-93dc9d073d19, 100%). Source: [worker-v11.mjs](worker-v11.mjs), commit 62fe16ea4d8fefabd1c1f0fc46fef2ea88f72a1d. Original compiler input catalog now covers 31 addresses, including the prior eight. Safe input catalog v2 pins corrected original MultiSend inputs. Bridge source catalog authenticates source hashes against retained archive evidence. Other reference-only contracts retain their existing evidence labels.

## Independent verification

The dedicated scan-source-verification workflow performs official compiler SHA-256 checking, network-isolated compilation and canonical transaction/receipt and runtime comparisons. It publishes accepted records under scan/verified; rejected records are not published as verified. Request triggers are specific to scan/verification-requests. The browser can export requests; automatic public dispatch is not configured. Live GET /api/index/verification/0xcd01ee483a91177dfd70e4feea4f9dfe150f3078 returned the accepted ProxyAdmin record and canonical chain evidence.

Initial run 46720741331: 14/31 accepted (7 exact, 7 immutable-normalized). Retry 46721651283: 15/17 accepted (14 exact, 1 immutable-normalized). Total 29/31: 21 exact creation/runtime, 8 exact creation and compiler-declared immutable-normalized runtime. For 13 older contracts historical runtime state was unavailable (missing trie node); the records explicitly state historicalRuntimeChecked:false. The canonical creation and current runtime are still checked. Two rejected Markets factory addresses: 0xf908a90a9e9a8e904ee884b82521e34996316373 (compiled 19507 bytes versus actual creation input 19875 bytes, first difference byte 1); 0x7f45011a0d3856fc1edd8713e5be1460845620fe (22502 versus 22649 bytes, first difference byte 21). Exact original compiler input still required; retained artifact evidence is distinct. Preserve accepted records. Larger DEX source-verified references exceed the available source-return limit; obtain exact complete standard JSON before independent compilation. UpgradeExecutor metadata discrepancy remains distinct.

## Tracing

RPC adapter version ad605f27-45f6-430a-96af-dd0dee6aa28a deployed as 44a28f22-587f-4c16-9fd5-b2d1d59458ba. GET /trace/{confirmed transaction hash} requests only fixed callTracer with bounded timeout, response size, reexec zero and receipt-block-keyed cache. General public JSON-RPC allowlist unchanged. Scanner v11 transaction UI exposes internal call trace button, verified visible on canonical ProxyAdmin deployment transaction. Live trace response explicitly unavailable because active Nitro lacks the debug namespace or historical execution state. node/mainnet-private-v2.json now enables debug at the private node on the next normal handoff (commit 3b56e2ce6534da9ac5885a8f6eb65a26b002bce5). No node restarted; no blockchain transaction submitted. Confirm successful trace after normal handoff. Historical tracing still depends on retained execution state; global internal-call indexing not implemented. No claim of complete Blockscout deployment or complete source coverage.
