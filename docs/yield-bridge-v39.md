# CurveYield Chain — launch design v39

2026-11-28. User amendment to [v38](yield-bridge-v38.md); [active configuration v63](../bridge/config-v63.json).

Initial startup testing will use alternating GitHub Actions workflows, each running a distinct Nitro node. Start the replacement before the incumbent ends so both nodes overlap during synchronization and handover. Use the real deployed Arbitrum One parent and chain 7333, not disposable-parent simulations. Preserve private authorized validation and sequencing. Only one node may exercise active sequencing and signing authority at once; hand over after canonical synchronization and incumbent quiescence. This is a finite software development and startup test campaign, not permanent application hosting or an indefinite workflow loop. Stop at the campaign's end. No permanent VPS is required before the initial testing campaign; select persistent hosting separately before sustained service.

Reuse the existing benchmark workflow and runtime configuration; actual cross-workflow handover is not yet implemented or verified. Retain all prior post-deployment economics deferrals and the private validator policy. No production transactions or spending authorized by this amendment.
