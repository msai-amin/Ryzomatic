"""Inventory immutable offline dependencies before signing the bundle."""
import hashlib
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
manifest = {}
for file in sorted(root.rglob("*")):
    if file.is_symlink() or not file.is_file() or file.name == "Checksums.json":
        continue
    with file.open("rb") as stream:
        manifest[str(file.relative_to(root))] = hashlib.file_digest(stream, "sha256").hexdigest()
(root / "Checksums.json").write_text(json.dumps(manifest, sort_keys=True), encoding="utf-8")
