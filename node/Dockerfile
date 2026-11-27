# v7 — Official upstream Nitro runtime for public-parent observer qualification.
FROM offchainlabs/nitro-node:v3.12.4-960ca0a@sha256:bb490fc886460c57f8d10f0cd8df9fc2180ba790583f0c35d89302d954218017
COPY observer-v3.json /etc/curveyield/nitro.json
ENTRYPOINT ["/usr/local/bin/nitro","--validation.wasm.allowed-wasm-module-roots","/home/user/nitro-legacy/machines,/home/user/target/machines"]
CMD ["--conf.file=/etc/curveyield/nitro.json"]
