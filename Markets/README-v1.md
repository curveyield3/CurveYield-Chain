# CurveYield Chain Markets deployment v1

## Scope and source evidence

Production Cloudflare Worker **markets**, deployed v225, full source read 2026-12-01. The chain 252 `CY_VAULT_CHAINS` entry and actual on-chain readbacks are the reference. Target RPC chain ID 7333 verified. No production Worker change, deployment, funding, transaction signature, market creation, or test run is authorized by this package.

| Role | Fraxtal reference | Native target treatment |
|---|---|---|
| Morpho | 0xcce2862aed7f2248063c3dcf6906582166c2b6ca | exact verified source |
| Owner V3 | 0xc715fc8944d565e27cc5598d8aeabb42e4ce71a0 | exact verified source |
| Fee Splitter V3 | 0x5f19be0378fb06ebacdf6eb2fdc2af15db38d198 | exact verified source shared with Owner V3 |
| AdaptiveCurveIrm | 0xf908a90a9e9a8e904ee884b82521e34996316373 | verified Ethereum counterpart 0x870aC11D48b15DB9a138Cf899d20F13F79Ba00BC; runtime matched after removing Solidity metadata and replacing immutable Morpho address |
| Omni IRM Factory V2 | 0x1ccd1b85b720f59efe1a485a0f1249c122bd1e77 | exact creation bytecode from original direct creation tx 0xa77a972bca952fa9824b2edbe642ac090611e0f5be5075afa89a11fabb74d289; append new governance constructor arg; six creation-code stores deployed internally |
| VaultV2Factory | 0x711bCE12269a3a496eFaABB8B9AD5A4485E08A24 | exact verified source |
| Protected vault factory | 0x304bbd0ac28e2c36c2e842a9680dc4193f4cc514 | minimal source substitutions: chain 7333 and native factory constructor propagation; controller deployed by factory |
| Omni adapter deployer V8 | 0x6a1ba08a8ba3e470e9827511bfcfc58d8df912b1 | minimal constructor substitution for initial owner; fee recipient defaults to owner and separately configured |
| CollateralYieldIRM | 0x1161c47629f30c904547d259fb4bb92e10169651 | optional: requires local vault with aprReady()/getAPR(); preserve exact source |
| Legacy adapter factory | 0x3d36d5a098881e34d391b01032126c1ee802b31c | optional: requires actual local CurveLend/Fraxlend registries |

The old fee splitters 0x2682d4b95386ffc7f5de064df2be89f16476942a and 0xc0890482e5b65b5d8fe9947eb362642435a107f9 are historical index inputs, not duplicated on a new chain. External CurveLend/Fraxlend registries, Ethereum opportunity protocols, cysdFXS collateral, WFRAX/frxUSD/sfrxUSD and Fraxtal price oracles are not native deployments of the Markets contract stack. No copied foreign addresses, historical markets or positions are introduced. Factory-created controllers, fee receivers, adapters and vaults are instantiated by the existing factories when needed. The independently archived old standalone controller is not a separate dependency of the current protected factory.

## Files and execution

- markets-deployment-inputs-v1.json: eight original unmodified Standard JSON input sets with compiler pins and provenance; exact Omni IRM creation bytecode, not a reconstructed source claim.
- deploy-markets-v1.mjs: build, next unsigned transaction, record confirmed receipt, verify final wiring and export Worker configuration.
- markets-config-v1.json: fill in the actual target deployer (Hub signer index 1 if using the existing Hub), governance and treasury. The Fraxtal Safe 0x47623C62f281807D615eeb4A2CEee9d97F9D3C49 has no code at its address on chain 7333; do not assume it is a functioning Safe there. Do not select substitute recipients. Use actual authorized target addresses. The fee values are Fraxtal-reference values in native units, not a decision that 0.1 CYD should be charged; review before running. The default enabled LLTV tiers 81% and 88% were individually read as enabled on Fraxtal; other tiers have not been exhaustively recovered. Explicitly adjust the array if authorized.

On a GitHub runner with Node 20+ and ethers v6 available (for example install with npm install --no-save ethers@6 in a checkout), run:
```sh
node Markets/deploy-markets-v1.mjs build Markets/markets-config-v1.json
```
This compiles each exact explorer input with its original compiler release/settings and performs only the two required chain-port substitutions. It emits markets-artifacts-v1.json; no tests or transactions. Preserve artifacts with the source bundle and script. The build has not been run; compilation, resulting deployed bytecode size and runtime parity of the adapted contracts remain unverified. The original source settings are retained and compiler diagnostics are surfaced.

After obtaining artifacts, execute the following with the actual authorized config and an available chain RPC. The script does not access private keys or submit transactions. Use the existing Blockchain Operations Hub for deployment signer transactions and the authorized governance wallet/Safe for governance calls. Only sign or submit with the relevant approval.

```sh
node Markets/deploy-markets-v1.mjs next Markets/markets-config-v1.json
# Send the exact emitted unsigned transaction through the authorized execution path.
node Markets/deploy-markets-v1.mjs record Markets/markets-config-v1.json 0xACTUAL_TRANSACTION_HASH
# Repeat next/record until complete.
node Markets/deploy-markets-v1.mjs verify Markets/markets-config-v1.json
```

Use the same config and receipt file throughout. Reconcile an existing successful receipt rather than resending after interruption. Direct Safe execTransaction receipts are accepted only if the inner call matches and the Safe emits ExecutionSuccess. Other nested/sponsored Safe paths require independently evidenced reconciliation rather than pretending the outer calldata is the expected call. No chain launch fee cap is silently repurposed for child-chain Markets transactions.

Order: deploy Morpho with deployment signer temporary owner, deploy Owner V3 and splitter, standard IRM, Omni IRM, native factory, protected factory, Omni adapter deployer, and any explicitly configured optional components. Configure splitter and allowlist Omni IRM factory through governance, set Morpho fee recipient, enable the approved IRMs and LLTVs while initial owner still has access, configure Omni adapter fees and recipient, then transfer Morpho ownership to Owner V3. Verify actual code, immutable wiring, template store bytecode, owners, fees and enabled tiers. The final Worker mapping is generated from receipt-derived addresses and creation block, not hardcoded. Worker chain-routing/RPC/index changes are separate and not applied automatically. Token and oracle configuration and actual initial market creation are separate once the target assets, oracle semantics and risk settings are known.

For optional legacyAdapter provide {curveFactory,fraxlendRegistry}; for optional defaultIrm provide {yieldVault,fallbackApr,collateralCap,borrowCap}, integer WAD strings for APR inputs. Its curve settings are market-specific; configure them before use in a real market. Do not assume wCYDx implements the yield APR interface. If not available, standard AdaptiveCurveIrm remains the default and the specialized collateral IRM is omitted; the general Omni factory remains available.

## Verification at delivery

Worker source and live reference chain bindings were checked; complete explorer inputs archived; six template-store addresses read; source substitution anchors each matched exactly once; standard IRM executable runtime matched the verified counterpart; child RPC confirmed ID 7333. No build execution, simulation, tests or broadcasts performed. No existing contract, Worker, launch runner or workflow changed. This is an unsigned deployment/configuration runner, not evidence of deployed Markets contracts.
