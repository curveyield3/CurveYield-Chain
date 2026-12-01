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

## CYDx source optimization — 2026-12-01

The three approved redundant-read removals are committed at d61e84729d4991b6bff59eaa8ed5e8f5d14eebdf, source blob 81149bbfe8a186daa4b2368cacba1e20951853de. Exact diff checked against the previous accepted blob ba23fa79c832c6864f3464e94bb7d43e6761fb35. No other Solidity source changes. Retain the gross-balance check before split transfers (the fee recipient may be the sender), ERC4626 conversion rounding, share fee split, exact underlying transfer checks, legacy ABI, route progression and delayed exemptions. No duplicate accounting system or helper contract introduced.

GitHub run 46723482572, job 142914937527, revision 55999c233d305f489bf7cfd5aa1a8360d3572b6c, success at 19:12 UTC. Artifact 15528465607, SHA256 0dd38739b2a66db59760efa6f453b13b38a6c40c5029b4325891c3268bc42967. Selected production candidate path contracts/out-modern/cydx-ir-1/CurveYieldXToken.sol/CurveYieldXToken.json; solc 0.8.25, Cancun, viaIR, optimizer runs 1. Runtime/creation 10724/12404 bytes, ABI hash 94c03549738fe65c7ebcca14ddace82f7465e3a82a6c66f0682af54c2f68c9c0 unchanged. Six existing parent-fork qualification cases passed, no failures/skips. Latest Arbitrum fork used after prior pinned historical state was unavailable. The earlier candidate run executed six successful tests but erroneously fell through to the old historical-fork branch; corrected conditional flow in successful run. Runs completed before ten-minute observation interval.

Original 10986/12482 bytes at legacy 200 runs; unchanged source viaIR 1 was 10677/12357 bytes. Approved three-read patch at identical viaIR 1 increases runtime 47 bytes (reduces redundant reads). Additional temporary comparisons: unified conversion engine 10845/12525; removing repeated redeem balance read 10727/12407. Both larger than approved source, rejected and not committed. Net saving from original profile 262 runtime and 78 creation bytes. No comparable fixed-block gas benchmark established; no gas saving claim. No major required logic identified as safely removable without sacrificing functionality. The v93 live Hub continues using the original retained vault artifact until its deployment bundle is explicitly replaced; this source/qualification update does not alter active deployment transactions or any on-chain contract.

## Removal of SushiBar compatibility — 2026-12-01

Owner explicitly removed the requirement for SushiBar compatibility while retaining ERC4626 deposit/mint/withdraw/redeem, transfer and withdrawal charges, routing and whitelist/exemption functionality. Only enter(uint256), leave(uint256) and the redundant sushi() asset getter are removed. The underlying token remains immutable, with the standard asset() getter. Proportional accounting, exact-transfer checks, fee and exemption logic are unchanged. Source commit d0b82df5e8b5b7652c185d893e322616bd01c78d, blob db25c6f96ef57c733e1dac90d96ff84ccd2bfe34. Existing qualification fixture calls standard ERC4626 methods, commit ca74b3893e9f907f8a189d4706d2b1aa826a612d. Exact source diff verified.

GitHub run 46724836658, job 142919819255, revision 0e77a9818d2ad32ef19f5e97c6c98f783ee97e29: Solidity 0.8.25, Cancun, viaIR, optimizer runs 1. Runtime/creation 10598/12278 bytes, down 126/126 from the previous approved three-read version and 388/204 from original V35. Six existing Arbitrum-fork tests passed, zero failed/skipped. Artifact 15528092047, sha256:82d101b9b083b0d6aca95ae3632b149f240a227b825f618faac0fc3b6d504fab. The run completed before the ten-minute observation interval.

The owner also identified timed distribution of added underlying tokens as necessary. Inspection establishes that current CYDx only implements immediate underlying donations through totalAssets() reading the token balance; no timed reward funding or unlock function exists. Timed distribution is a new accounting feature, not a removal. Duration, overlapping funding treatment and the disposition of locked rewards when the last holder exits have not been specified for CYDx; no new economic policy or distribution implementation has been silently selected. The existing Hub v93 continues using the original retained artifact; the qualified alias-removal artifact has not been activated and no production transactions were made.
