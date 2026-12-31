"""Verify the assembled binary and make a test-only archive for Actions."""
import hashlib
import json
import os
from pathlib import Path
import sys

root = Path.cwd()
sys.path.insert(0, str(root / "scripts"))
from ghost_updater import validate_distribution
from package_ghostgram import pack_release

folder = root / "dist/GhostGram"
info = json.loads((folder / "distribution.json").read_text(encoding="utf-8"))
files = validate_distribution(folder, info)
if "ghost/_internal/ghost_ws.dll" not in files:
    raise RuntimeError("The native WebSocket library is missing")
if any(set(Path(name).parts) & {"tdata", "build.local.ps1", ".git", ".ghostenv"} for name in files):
    raise RuntimeError("Unexpected local data")
if info.get("release_version"):
    raise RuntimeError("This job produces test builds only")
workspace = Path(os.environ["GITHUB_WORKSPACE"])
archive = workspace / "GhostGram-Windows-x64.zip"
pack_release(folder, archive)
digest = hashlib.sha256()
with archive.open("rb") as stream:
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(block)
(workspace / "SHA256SUMS.txt").write_text(digest.hexdigest() + "  " + archive.name + "\n")
