# v2 — Official upstream Nitro runtime for public-parent observer qualification.
FROM offchainlabs/nitro-node:v3.12.4-960ca0a
COPY observer-v1.json /etc/curveyield/nitro.json
ENTRYPOINT ["/usr/local/bin/nitro","--validation.wasm.allowed-wasm-module-roots","/home/user/nitro-legacy/machines,/home/user/target/machines"]
CMD ["--conf.file=/etc/curveyield/nitro.json"]
