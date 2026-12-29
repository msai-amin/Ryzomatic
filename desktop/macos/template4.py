"""Use the same Qwen3 chat template for 4B and 8B, staging only."""
import hashlib
import json
from pathlib import Path
import sys

root = Path(sys.argv[1])
target = root / "manifests/registry.ollama.ai/library/qwen3/4b"
template = root / "blobs/sha256-ae370d884f108d16e7cc8fd5259ebc5773a0afa6e078b11f4ed7e39a27e0dfc4"
raw = template.read_bytes()
digest = hashlib.sha256(raw).hexdigest()
assert template.name == "sha256-" + digest
record = json.loads(target.read_bytes())
layer = next(item for item in record["layers"] if item["mediaType"] == "application/vnd.ollama.image.template")
layer.update(digest="sha256:" + digest, size=len(raw))
target.write_text(json.dumps(record, separators=(",", ":")))
