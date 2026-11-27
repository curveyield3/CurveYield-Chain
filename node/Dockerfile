# v1 — Standalone Nitro using the image pinned by the Phase 0.0 benchmark.
FROM ghcr.io/offchainlabs/arbitrum-litro@sha256:a97b91a91e22f7b8d8a5a104fdcdad7d24136e7caab42d4341bf67fb300717ec

# The deployment mounts the generated chain configuration at runtime.
HEALTHCHECK NONE
ENTRYPOINT ["/usr/local/bin/nitro"]
CMD ["--conf.file=/etc/curveyield/nitro.json"]
