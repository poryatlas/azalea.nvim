"""Check a local bare cache before entering an offline provisioning test."""
import json
import os
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
cache = Path(os.environ["AZALEA_PLUGIN_CACHE"])
pins = json.loads((root / "lazy-lock.json").read_text(encoding="utf-8"))
if not cache.is_absolute() or len(pins) != 9:
    raise SystemExit("Expected an absolute mirror directory and nine lock entries")
for name, pin in pins.items():
    sha = pin["commit"]
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise SystemExit(f"Invalid revision for {name}")
    path = cache / (name + ".git")
    actual = subprocess.check_output(
        [os.environ.get("GIT_BIN", "git"), "--git-dir", str(path),
         "rev-parse", "--verify", sha + "^{commit}"], text=True
    ).strip()
    if actual != sha:
        raise SystemExit(f"Invalid mirror for {name}")
