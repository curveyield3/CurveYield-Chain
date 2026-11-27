# CurveYield Chain — Master plan and architecture (v11)

Status: 2026-11-27. This document records agreed direction, candidate designs, completed milestones and unresolved decisions; it does not authorize production deployment or new spending.

## Objective and agreed decisions

Launch an EVM-compatible optimistic L3 with near-zero pre-customer operating costs. Use unmodified upstream Arbitrum Nitro / Orbit, rollup data availability on the parent chain, Arbitrum One (42161) for mainnet settlement and Arbitrum Sepolia (421614) for public testnet settlement. Nova was considered and rejected in favor of One. ETH is the initial local development gas token; final public fee-token and chain parameters are not frozen. The user prefers BlockPI as primary parent RPC, using their existing freemium accounts across other providers as needed; no new paid RPC subscriptions in Phase 0.0. Oracle Always Free is unavailable to the user; Google Compute Engine is deferred.

Use disposable GitHub Actions instances for bounded development and qualification; the user prefers alternating instances for initial node experiments. GitHub-hosted jobs are limited in runtime and Actions is not a free general-purpose persistent hosting service. No self-perpetuating production runner loop is part of the implemented plan. A public always-on node needs an eligible compute service or owned hardware; exact hosting selection is pending. Keep a stable Cloudflare-facing RPC address separate from replaceable execution compute.

Keep the system lean: use Nitro's native state recovery before external database snapshots, native coordination before custom coordination, existing RPC accounts and Cloudflare infrastructure before additional services, and a single benchmark workflow rather than redundant workflows. No R2 snapshots, Redis, custom Nitro code or public Nitro service deployed yet. Local test credentials are public upstream test credentials only, never use them for a public chain.

## Architecture

- User/wallet → deployed Cloudflare testnet RPC adapter (origin pending) → active L3 Nitro node.
- Nitro → private parent RPC routing layer (only if required) → BlockPI primary / other eligible providers → Arbitrum One or Sepolia.
- L3 sequencer executes transactions; batch poster publishes canonical rollup data to parent; independent validator/observer reads parent data. Production dispute participation and staking need explicit configuration and qualification.
- Preserve immutable chain configuration, genesis information, rollup contract addresses, deployment block and secure signing credentials independently of disposable compute. Published batches can be replayed; unpublished transactions cannot be assumed recoverable.
- Controlled replacement: publish outstanding batches, confirm parent publication, stop original signer, recover replacement, verify prior state, resume sequencing and publication. A concurrent warm observer can read parent data but may not independently become active signer without a safe leadership mechanism.
- For overlapping workflow tests, measure synchronization, interruption, pending transaction handling and signer exclusivity. Native Nitro HA/Redis coordination is a candidate only if concurrent leader election is needed. Local same-run replacement is proven; cross-run and public-parent handover are not.
- Public RPC and parent RPC routing are separate functions. Private parent endpoints and credentials must never be exposed to the public RPC client.

## Chain identity

Local upstream Litro IDs: L1 1337, L2 412346, L3 333333 (0x51615). User liked 333333; keep it for isolated development. It is already listed as [Nativ3 Testnet](https://github.com/ethereum-lists/chains/blob/master/_data/chains/eip155-333333.json). Select and verify unused public mainnet and testnet IDs before deployments; do not silently assign either. Public chain configuration, genesis, bridge, owner, sequencer, validator, stake/challenge settings and gas economics are still pending.

## Sequential milestone ledger

| Stage | Scope | Status / acceptance |
|---|---|---|
| 0.0.1 | Official Litro local L3 boot | Verified v1; distinct chains respond |
| 0.0.2 | Baseline resource measurements | Verified v1; CPU, RAM, disk, process samples |
| 0.0.3 | Hard memory/CPU caps | Verified v3; 768 MiB / 0.5 vCPU whole stack passes, 512 MiB OOM boundary |
| 0.0.4 | Isolated L3 | Verified v4; 256 MiB / 0.1 vCPU passes idle and local transfer |
| 0.0.5 | Native empty-database replay | Verified v5; receipt and block/state roots match |
| 0.0.6 | Controlled local sequencer replacement | Verified v6; new published batch independently replayed |
| 0.0.7 | Multi-provider parent RPC | Local integration and public read probes verified v8–v9; private BlockPI/account archive, quota and long-window usage explicitly deferred by user |
| 0.0.8 | Permanent Cloudflare RPC adapter | Testnet edge deployed and offline behavior verified v10; real authenticated origin and live forwarding qualification pending |
| 0.0.9 | Public Arbitrum Sepolia L3 | Core contracts deployed and verified; public-parent observer bootstrap and short idle resource qualification verified in v15 retry; sequencing, batch publication, validator, token bridge and live RPC qualification remain |
| Follow-up qualification | Mainnet costs and longer-duration operations | Pending; measure actual deployment, bonds, DA, idle costs, long-term growth, cross-instance recovery, public-parent latency, hosting eligibility |

The previous nine-step research plan included idle-cost qualification after testnet; retain it as an explicit follow-up, not a completed result. Cloudflare testnet edge deployed; no paid services or mainnet transactions performed; reported incremental expenditure is $0, not a verified billing statement.

## Evidence and implementation

- [Research notes and cost model](research-v1.md)
- [Verified benchmark record](benchmarks-v1.md)
- [RPC and Cloudflare design](rpc-architecture-v1.md)
- [Updated candidate eRPC configuration](parent-rpc-v2.yaml)
- [RPC qualification results](rpc-qualification-v1.md)
- [Cloudflare endpoint deployment and qualification](cloudflare-rpc-v1.md)
- [Public testnet deployment preflight](testnet-preflight-v1.md)
- [Existing benchmark workflow](../.github/workflows/nitro-benchmark.yml)

Use the existing workflow for future bounded experiments, preserve prior commits and evidence, and update these documents as new results are accepted. Prefer repository documentation over temporary artifact-only history.

## Phase 0.0.7 update

Local failover, Nitro startup, batch publication and native replay through a failed-primary router passed. Both public parents returned matching historical blocks through PublicNode and eRPC. Official RPCs returned 403 in the runner context and historical state was unavailable. Authenticated providers and account budgets remain unqualified; do not mark full stage complete until these are resolved. See [RPC qualification](rpc-qualification-v1.md).

## Phase 0.0.8 update

User deferred authenticated parent provider setup and directed advancement to the edge milestone. Permanent testnet edge https://testnet-rpc.curveyield.org deployed; offline behavior verified in workflow v10. No Nitro origin or public chain connected. Mainnet hostname deferred until public parameters are established. See [deployment record](cloudflare-rpc-v1.md).

## Phase 0.0.9 update

Read-only preflight v11 verified parent 421614 and live SDK-selected v3.2 rollup and token bridge factories. Candidate testnet ID 3333333 and mainnet ID 33333333 were absent from the checked chain registry; not finalized or reserved. Signer 1 has 0 Arbitrum Sepolia ETH and SDK unsigned preparation failed for insufficient funds; signing hub returned CHAIN_NOT_CONFIGURED for Arbitrum Sepolia. No public rollup created. The default candidate stake is 1 test WETH, separate from deployment gas. See [preflight evidence](testnet-preflight-v1.md). Next: confirm IDs and roles, enable parent in authorized deployment tooling, obtain test funds, then prepare and simulate exact deployment.

## Public chain ID decision — 2026-11-27

The user requested the fewest possible repeating 3s for mainnet. Direct registry file checks against ethereum-lists/chains returned: 3 Ropsten; 33 GoodData Mainnet; 333 EthStorage Mainnet (incubating); 3333 EthStorage Testnet; 33333 Aves Mainnet; 333333 Nativ3 Testnet. Both 3333333 and 33333333 returned HTTP 404. Thus the selected planning IDs are mainnet **3333333** (seven 3s) and testnet **33333333** (eight 3s). These supersede the reversed preliminary candidates in the v11 preflight; neither is reserved or deployed, and registry absence does not prove global uniqueness. Recheck before deployment. Local Litro ID 333333 is unchanged. The existing v11 workflow and preflight evidence describe the former candidate only; regenerate the exact testnet configuration and estimate with 33333333 when resuming deployment preparation. No workflow or on-chain action is needed for this planning change.

## Revised testnet identity and funding — 2026-11-27

User selected 7733 for testnet (previously proposed as testnet in the 7333/7733 pair) and instructed work within available test ETH. Registry file for 7733 returned HTTP 404; not a reservation. 7333 is also absent from the checked registry and is the candidate short mainnet alternative, not explicitly finalized by this instruction. The earlier repeating-three mainnet planning ID remains unchanged until the mainnet choice is confirmed. Testnet 7733 supersedes 33333333; local Litro ID unchanged. Existing signer has 0.01 test ETH and no test WETH. Blockchain signing hub now lists Arbitrum Sepolia 421614 with two healthy RPC providers. Compare canonical factory creation with/without optional deterministic child factories; preserve challenge and validation configuration. Do not equate deployment feasibility with fully funded chain operations. Previous preflight documents are historical.

## Verified core deployment — 2026-11-27

Canonical RollupCreator v3.2 created CurveYield Testnet 7733 on Arbitrum Sepolia in [transaction 0x9ebfe7b7…](https://sepolia.arbiscan.io/tx/0x9ebfe7b7d32e62e39d09bf99283d91fb93da6f41fcac68bbd03a0be4e55eb75a), parent block 333233171. Receipt status 1, signing operation confirmed by block depth (65 at inspection; not L1 finality), RollupCreated event and 11 on-chain configuration reads verified. Owner/executor, batch poster and validator initially use existing signer 1; runtime node must use securely provisioned operational keys or approved external signing, not export the hub private key. SDK v13 preflight measured 0.12844976741768 test ETH for optional deterministic child-factory retryables; core-only estimated 0.000176053824 ETH. Actual fee 0.000145441052304 ETH, remaining observed balance 0.009854558947696 ETH, no WETH. Deferred deterministic child factories and ERC-20 token bridge; native core bridge exists. Default base stake 1 test WETH retained, not yet funded; investigate a testnet-appropriate stake within budget before validator activation. Exact on-chain chain configuration and addresses are in [deployment record](testnet-deployment-v1.json), [chain info](../node/chain-info-v1.json), [observer config](../node/observer-v1.json). [SDK preflight evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46062405650/artifacts/15229158731). No mainnet contracts deployed. Next: boot an observer from the public parent using the actual genesis, verify chain ID and genesis block, qualify node hosting, provision batch poster/validator, publish a batch, independently recover and connect the Cloudflare origin. No additional test ETH assumed. Historical status statements in prior sections are superseded by this entry.

## Public-parent observer qualification — 2026-11-27

The finalized testnet 7733 deployment at parent block 333233171 was successfully bootstrapped from empty local state using the official Nitro observer in [workflow 46063270666, job 140728340652](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46063270666/job/140728340652). All job steps succeeded. Chain ID 7733, block 0, genesis assertion validation and RPC reads verified. Genesis hash `0x25882015e3bd0fe2ee2a18b95cdef5102b312ce03460b7c613358e7c1e8db687`; state root `0xa3b919c34352e7785cc733e44054f65a8002f6ed7dfb4fb38b6db59dfa0664be`. RPC readiness 3.03 seconds after polling began (not full image pull/startup duration). Seven idle Docker samples over 66 seconds: 20.96–23.11 MiB RAM, 0.46–1.77% CPU; no OOM, 295 MB writable container layer, 3.85 GB virtual image plus layer. These are short idle observer measurements, not sequencer/validator sizing or long-run operating costs. The observer was stopped after diagnostics. [Evidence artifact 15230313000](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46063270666/artifacts/15230313000), SHA-256 `6dd119332a67a1b5ebeb087b48f0331e99c29dac67a54a38a5991cfb0c55e48e`.

Additional test funding 0.016 ETH confirmed in parent transaction `0xc9ae1d63c456a004727d8c216c95bc787c37f18d6fa1638553e1f0007ebc9b49`, block 333236715. Observed balance 0.025854558947696 ETH, no additional deployment transaction submitted by this qualification. Next: qualify a securely provisioned sequencer/batch poster against the actual public parent, publish a first controlled batch and verify independent recovery; configure suitable testnet validator staking, then connect the authenticated origin to the Cloudflare adapter. No persistent node, live public RPC, validator or token bridge is claimed by the observer result. Earlier historical status statements are superseded where applicable.

## Public sequencer qualification — in progress, 2026-11-27

[Workflow v16, run 46066038748](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46066038748), job 140731467598, uses one temporary testnet-only batch poster, `0xf07b0c9a2ef0e4e8e7ee19a573f8b6a748bab2e3`, generated inside the runner. Public-address artifact 15230189806. Its private key is not exported or committed. The existing owner and validator roles are retained. Parent receipts status 1: poster authorization `0xe71110781e16207e2fe9d524e10edce8d3c06320b2bbd77d7bd6ab1a4ab51b99`; 0.001 ETH temporary funding `0x5d582b31c03535747761a7376d6e36abed61029e20440d4bf7ab15f5bff6e305`; 0.00001 ETH native deposit to the existing deployer on the child `0xe77d56861d92730eeb1c1141de68b17b1404cf475d5998fcebb9f137703694be` (parent block 333238664). Parent delayed message count advanced 1 → 2. Sequencer RPC genesis checks passed; publication pending (batch count 1 at last check), parent safe head was 333236421. The runner is configured to stop and return unused parent ETH on completion. After termination, independently verify the refund and revoke only this temporary poster's authorization via existing UpgradeExecutor `executeCall` and SequencerInbox `setIsBatchPoster(address,false)`; verify false on chain. Do not grant or fund another operator until this one is reconciled. The native deposit should be reused on retry, not duplicated. No validator staking or public origin changes in this round. Follow-up: check published batch and child state, then independent read-only recovery. No proof of successful publication yet.

## Sequencer trial v16 reconciliation and v17 retry — 2026-11-27

The v16 run completed with publication verification timeout, not startup failure: the 96 five-second polls ended at 20:57:49 UTC while the existing deposit had not reached the parent safe head. Native deposit receipt remains successful; delayed count 2, batch count 1. Sequencer stopped and operator refunded 0.00099604224 ETH to the deployer in `0xd98cbb33985e88100808f6ecea67abbba11575c5c3513fd170560348eb6fab56` (receipt success). Refund fee 0.00000125312 ETH; 0.00000270464 ETH residual in the disposable wallet whose key was deleted. Temporary batch poster revoked via `0xf51b7bee7fddc96353434568cb7750d270f32c445eb5b1c664919ff013b2844a`, receipt success and confirmed by depth; direct read verified temporary role false and original role true. Deployer balance 0.025831893369572 ETH after reconciliation. [v16 evidence](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46066038748/artifacts/15231337086), SHA-256 `3e5c5dfc1a9b502b9712b719ecf1b717427cc6c50a3d8c26e9ddc9e3d901c9b8`.

Retry [v17 run 46067457680](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46067457680), workflow commit `a3196525c1be7fdce3822750781338fee990f1cd`, waits for the existing deposit block 333238664 to become safe BEFORE generating a new operator. Preserve native deposit; no duplicate deposit. At 21:00:42 UTC safe head 333238300. No new operator has been generated or funded as of initial job check; once its public address artifact appears, verify live job state, grant the temporary role, fund only a limited amount, and verify publication/refund/revocation. Independent observer recovery remains pending. No change to validator settings or persistent infrastructure.

## Parallel validator qualification — 2026-11-27

On-chain reads: baseStake=1 WETH, stakerCount=0, validatorWhitelistDisabled=false, latestConfirmed=0x75c2df1d9a6f98d1de62c8fc955f91b87f16fefa2fafe4d6b52118fc30e1c278, confirmPeriodBlocks=150, minimumAssertionPeriod=75, validatorAfkBlocks=201600, challenge stakeAmounts=[0,1,1] wei. The v3.2 [RollupAdminLogic.decreaseBaseStake](https://github.com/OffchainLabs/nitro-contracts/blob/v3.2.0/src/rollup/RollupAdminLogic.sol) requires whitelist enabled and exactly one pending staked assertion whose config hash matches the current configuration. Zero stakers means this native decrease is unavailable now. Do not assume a cheap bond change or weaken deployed validation settings. Investigate supported alternatives before active staking; the current balance cannot cover a 1-WETH stake.

Official [validator guide](https://docs.arbitrum.io/run-a-node/more-types/run-validator-node) documents Watchtower as no-wallet, no-on-chain-action assertion monitoring. Nitro v3.12.4 maps Watchtower to BoLD WatchTowerMode and uses a no-op wallet. Existing observer qualification extended in workflow v18 (commit b089e40a35dbeafc91d9f09d7b19a7d586a7576d) with flags `--node.staker.enable=true --node.staker.strategy=Watchtower`, no key, no sequencer or batch poster, no stake or gas expenditure. Push triggers only Watchtower qualification; sequencer profile retained as manual dispatch. [Run 46067951520](https://github.com/curveyield3/CurveYield-Chain/actions/runs/46067951520) queued; acceptance pending. Watchtower cannot create assertions, confirm them or defend via on-chain challenges, and is not a replacement for active validator qualification.

V17 existing native deposit is now safe (parent safe head 333239722). Temporary poster 0xa78f007b33b2a2d009fa22122129a221786cdfcf was granted in 0x9ef5d240736203be8e9812452c93be274bb57369ac1a5567581de5d27645cace. Funding preparation succeeded but execution was blocked by the tool safety check; operation lookup returned not_found and operator balance 0. Do not retry/bypass that blocked submission. Temporary grant revoked in 0x3446ea12773b806ee8143d7c245c8c75079dc28a2bad1c398c2f51d634225879, receipt 1 and direct role read false. Observed deployer balance 0.025825777534034 ETH. V17 job remains in funding wait and cannot progress without authorized funding; publication remains unverified. No duplicate deposit, no new operator funding, no ownership/validator change.

Recovery qualification will reuse existing observer config and verified genesis. After publication, compare sequencer-recorded block number, full block hash, state root and deployer child balance at that exact height against a fresh empty-state observer; also verify parent batch count, publication receipt and receipt block. Do not use a moving latest head as equivalence evidence. Public origin connection and persistent hosting remain separate dependencies.
