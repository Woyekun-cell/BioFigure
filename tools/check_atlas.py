"""Verify the pinned, static Atlas tree. No repository scripts run from the snapshot."""
import hashlib
import json
import re
import subprocess
import sys
import shutil
import tempfile
from pathlib import Path

ROOT_FILES = set("""index.html gallery.json atlas-start.js atlas.css atlas.js gallery-pages.css
gallery-pages.js showcase.js sky.css sky.js""".split())
ROOT_DIRS = {"about", "assets", "card-previews", "figures", "resources", "review", "vendor"}
LIMIT = 1_000_000_000


def fail(reason):
    raise ValueError(reason)


def check(site, expected, output=None):
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=site)

    if not re.fullmatch("[0-9a-f]{40}", expected) or git("rev-parse", "HEAD").decode().strip() != expected:
        fail("Unexpected snapshot")
    if git("status", "--porcelain", "--untracked-files=all"):
        fail("Site checkout has changed")
    paths = set()
    for record in git("ls-tree", "-rz", "HEAD").split(b"\0"):
        if not record:
            continue
        meta, path = record.split(b"\t", 1)
        name = path.decode()
        if not meta.startswith(b"100644 blob ") or "\\" in name:
            fail("Only regular files are accepted")
        if name == ".nojekyll" or name in ("tools/build_atlas_shell.py", "tools/build_card_previews.py"):
            continue
        if name not in ROOT_FILES and name.split("/")[0] not in ROOT_DIRS:
            fail("Unexpected file outside the Atlas")
        if any(part.startswith(".") for part in name.split("/")):
            fail("Hidden file")
        paths.add(name)
    if not ROOT_FILES <= paths:
        fail("Missing site files")
    size = sum((site / name).stat().st_size for name in paths)
    if size > LIMIT:
        fail("Pages size limit exceeded")
    rows = json.loads((site / "gallery.json").read_bytes())["figures"]
    if not rows or len(rows) != len({r["id"] for r in rows}):
        fail("Empty or duplicate cards")
    required = set()
    for row in rows:
        if not {row["image"], row["thumbnail"]} <= paths:
            fail("Missing preview")
        for kind in ("code", "data"):
            for item in row["resources"].get(kind, []):
                name = item["url"]
                if name.startswith("https://") and item.get("origin") == "github":
                    continue
                if name in required:
                    if name.split("/")[2] != item["sha256"]:
                        fail("Inconsistent reference")
                    continue
                digest = item["sha256"]
                if not re.fullmatch("[0-9a-f]{64}", digest) or name != f"resources/files/{digest}/{item['name']}":
                    fail("Unexpected resource path")
                if name not in paths or hashlib.sha256((site / name).read_bytes()).hexdigest() != digest:
                    fail("Resource integrity check failed")
                required.add(name)
    if required != {p for p in paths if p.startswith("resources/files/")}:
        fail("Unlisted resource")
    print(f"Verified {len(rows)} cards, {len(required)} resources, {size} bytes")
    if output:
        # Match the Pages action's system tar layout, including directory entries.
        with tempfile.TemporaryDirectory() as folder:
            for name in sorted(paths):
                target = Path(folder) / name
                target.parent.mkdir(exist_ok=True, parents=True)
                shutil.copyfile(site / name, target)
            with Path(output).open("xb") as archive:
                subprocess.run(["tar", "--directory", folder, "-cf", "-", "."],
                               stdout=archive, check=True)


if __name__ == "__main__":
    check(Path(sys.argv[1]), sys.argv[2], *sys.argv[3:])

