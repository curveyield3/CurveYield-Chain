# CurveYield freezer data relay v8 — CYD and CYDx

Supersedes v7's token nomenclature and active deployment targets. Preserve all existing native Nitro, vault accounting, LayerZero authentication, native alias authentication and nonce behavior.

## Token identities

- Arbitrum One: original ERC20 CYD, 0xcd01ee483a91177dfd70e4feea4f9dfe150f3078. Other supported EVM chains use their verified bridged CYD ERC20 directly. No separate wCYD wrapper is required outside CurveYield.
- CurveYield 7333: native CYD; existing wCYD ERC20 at 0xd9b468e3c5ef0f43882d6f7f3c92d3e1e5eaacdf is the ERC4626 underlying.
- Vault share name CurveYield Vault, symbol CYDx on every chain. Constructor metadata only; reuse accepted CurveYieldXToken V35 artifact from run 46119355442, artifact 15252893335 (SHA256 5b60b7a5b54d0ea6a9be4baf612e45beaaceada92b4fffc8a5e305e5f08e4ae8). ERC4626 rate conversions and existing share fee and exemption logic are unchanged.

## Contract and ABI changes

SidechainFreezerV3 (blob f0e33834924dea9e2dbb4b5d7d4bdadbedf90c21) reads CYD and CYDx, including FrozenCYDx() in place of FrozenwCYDx(). MegaFreezerV8 (blob 6307bb320a27901a52e342ac20321de501ca07eb) retains actual local wCYD custody, names the share fields localCydx/localCydxAssets/globalCydxAssets and adds remote direct CYD to globalCyd rather than globalWcyd. The 15-word getStats tuple order and total frozen supply remain unchanged; the old direct-CYD category assignment is corrected. FreezerReporterV8 (blob 10e328c16518917428b1bbf1c70f388a30c8f8f6) renames the two snapshot fields to frozenCYD and frozenCYDxAssets. The 64-byte LayerZero message, 4-word native Orbit snapshot, existing function/event signatures and totalSupply() semantics remain unchanged. Existing remote Sender V6 can be reused unchanged for sendReport(false, options), because the ABI and wire layout are compatible.

## Active deployment order

Hub v93, version 302f1d2d-4661-4e5b-a96f-10534c8c38af, deployment 512ca11e-a4e1-4cd6-9e92-e85edea53614, 100%. Start a new sequence on the existing authenticated dashboard. An already-persisted older sequence retains its original versions and receipts.

1. Deploy or reuse verified CYDx on Arbitrum using the connected wallet; owner = connected wallet. Deploy or reuse verified CYDx on CurveYield using Hub signer 1; owner = existing governance Safe. Blank vault fields mean deploy. New fee rates and request fee start at zero; block delay/duration are editable before deployment, initial UI values 0/1. No invented fee rates. Initial fee recipient is the corresponding owner until the freezer exists.
2. Wallet deploys SidechainFreezerV3 and ArbitrumFreezerReporterV8. Hub signer deploys CurveYieldFreezerReporterV8 and MegaFreezerV8. Use CYD on Arbitrum and wCYD on CurveYield as respective vault assets.
3. Wallet sets the master reporter's child receiver and Arbitrum CYDx fee recipient to the local freezer.
4. Wallet authorizes the existing Safe's exact two-call batch to set MegaFreezer reporter and CurveYield CYDx fee recipient to MegaFreezer. Hub signer submits and pays gas.
5. Connected wallet approves the actual CYD retryable gas deposit and publishes first aggregate through existing Orbit Inbox. Verify native receiver nonce and all three reported amounts and MegaFreezer reads. No new LayerZero endpoint on CurveYield. Additional remote source setup, operational DVN signing, price oracle selection and actual production redemption remain separate.

New Arbitrum request fee is zero: the sidechain custody contract does not accept native ETH, so nonzero native exemption-request fees to that recipient are not supported without a separately authorized correction. This does not affect ERC4626 reads, withdrawal charges or share fees.

## Build and qualification

- GitHub run 46719662715, job 142901289768, exact revision ca3f303b5ca14a8b9aedd28913331040294888a0, passed 2026-12-01 18:52 UTC. Earlier run 46719412718 failed at workflow validation (expression length); moving the read token to the existing step environment corrected it.
- Solc 0.8.25, Cancun, viaIR, optimizer runs 1000: Arbitrum reporter 3380/3721, CurveYield reporter 499/675, MegaFreezer 2421/2652, SidechainFreezer 740/899 runtime/creation bytes. Accepted XToken 10986/12482 bytes (original optimizer profile, not recompiled as a new production artifact).
- Adapted existing scoped Orbit qualification V2: 1 passed, 0 failed/skipped. Live parent fork Inbox submission and exact payload plus simulated native aliased delivery on separate child fork. Actual production retryable redemption remains unverified. No production transaction broadcast. Build completed before ten-minute observation interval.
- Artifact 15526842497 SHA256 2cc1e4dd78da07e748cd5c62af05647cfb9fc851a566fb91a8cc83948b32cbcb. Permanent bundle contracts/deployment/freezer-artifacts-v2.b64, commit 0a3014766d4be998d4307442f184d450ef49a094, decompressed SHA256 dd43a40809a937d2eeff30a8ec3a6640d73bf33baf55ee3629dc5559b27aa698.
- Hub backend v2 and UI v2 committed. Live page and Cloudflare deployment verified. No connected-wallet or Hub signer production transactions initiated by this update. Existing signer bindings and unrelated deployment code preserved.
