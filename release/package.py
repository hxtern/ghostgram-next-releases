"""Verify the release with the same code used by the desktop updater."""
import json
import os
from pathlib import Path
import sys
import tempfile

root = Path.cwd()
sys.path.insert(0, str(root / "scripts"))
from ghost_release import ASSET_NAME, MAX_ARCHIVE, unpack_release, release_version
from ghost_updater import validate_distribution
from package_ghostgram import pack_release

folder = root / "dist/GhostGram"
manifest = folder / "distribution.json"
info = json.loads(manifest.read_text(encoding="utf-8"))
version = os.environ["RELEASE_VERSION"]
release_version(version)
if info["tag"] != os.environ["TELEGRAM_TAG"] or info.get("release_version"):
    raise ValueError("Unexpected upstream version or previously packaged release")
files = validate_distribution(folder, info)
if "ghost/_internal/ghost_ws.dll" not in files:
    raise ValueError("Native WebSocket library missing")
for name in files:
    if set(Path(name.lower()).parts) & {"tdata", "build.local.ps1", ".git", ".ghostenv"}:
        raise ValueError("Local files in distribution")
info["release_version"] = version
manifest.write_text(json.dumps(info, indent=2), encoding="utf-8")
archive = Path(os.environ["GITHUB_WORKSPACE"]) / ASSET_NAME
pack_release(folder, archive)
if not 0 < archive.stat().st_size <= MAX_ARCHIVE:
    raise ValueError("Release exceeds the updater download limit")
with tempfile.TemporaryDirectory() as work:
    unpack_release(archive, Path(work) / "stage", "v" + version)
print("Updater verified", len(files), "files from", archive.name)
