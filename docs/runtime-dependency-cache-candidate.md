# Runtime dependency cache candidate (not live)

The active mainnet handoff installs eth-account 0.13.7, PyYAML 6.0.2 and redis 5.2.1 and separately downloads an accepted Nitro artifact. This branch tests its Python dependency path on fresh hosted runners, with no production inputs or secrets. It records cold download/install, cache restore, warm offline install, exact wheel lock and matching installed package inventories. The benchmark lock is observational, not yet approved for production.

## Production rollout after independent review

1. Review and pin the full wheel lock and Python/runner ABI. Publish an immutable, reviewed public dependency bundle; check hashes independently of the cache.
2. Restore just the wheel directory using exact OS/architecture/Python ABI/lock digest key, no prefix fallback. Install into a fresh venv with --no-index --require-hashes; on absence or failed integrity check, retrieve only the approved locked wheels and repeat verification. Do not trust a lock generated from restored files in the production job.
3. For the Nitro binary, optionally restore only the accepted public artifact archive, keyed by approved artifact digest, never a runtime directory. Reapply existing archive SHA, patch hash, upstream commit, build run ID, and binary SHA checks on every restore. On mismatch, discard cached archive and fetch the accepted artifact via existing path. Do not alter any authorization, signing, journal, checkpoint, or node boot logic.
4. Compare cold and warm wall-clock stages, including restoration overhead, against the same successful runner baseline. Keep cold fallback and bounded timeouts. Roll out on a later controlled handoff only after benchmark and compatibility checks.
5. Never cache credentials, configuration containing secrets, chain databases, signed transactions, journals, account state, sockets, or any private artifact. Existing durable state and evidence paths remain separate.
