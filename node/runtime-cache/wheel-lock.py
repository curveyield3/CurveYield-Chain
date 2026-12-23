#!/usr/bin/env python3
"""Build/check a public dependency wheelhouse. No node state or credentials."""
import hashlib, pathlib, sys, zipfile, email
from collections import defaultdict
root = pathlib.Path(sys.argv[1])
entries = defaultdict(list)
for wheel in sorted(root.glob("*.whl")):
    with zipfile.ZipFile(wheel) as z:
        metadata = [name for name in z.namelist() if name.endswith(".dist-info/METADATA")]
        if len(metadata) != 1:
            raise SystemExit("Invalid wheel metadata")
        message = email.message_from_bytes(z.read(metadata[0]))
    name, version = message["Name"], message["Version"]
    if not name or not version: raise SystemExit("Missing wheel identity")
    entries[(name.lower().replace("_","-"),version)].append(hashlib.sha256(wheel.read_bytes()).hexdigest())
if not entries: raise SystemExit("Empty wheelhouse")
names = [key[0] for key in entries]
if len(set(names)) != len(names): raise SystemExit("Multiple versions in wheelhouse")
lock = "".join(f"{name}=={version} " + " ".join(f"--hash=sha256:{h}" for h in sorted(hashes)) + "\n" for (name,version),hashes in sorted(entries.items()))
sys.stdout.write(lock)
