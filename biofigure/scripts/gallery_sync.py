"""Cache the public index or all card assets, or install a verified local Pages worktree."""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from http.client import HTTPException

from gallery_cache import (
    LOCAL_RELEASE,
    UI_FILES,
    OnlineGallery,
    _relative,
    catalog_resources,
    installed_release,
    linked_resource,
)
from personal_style import default_path


def _git(site, *args):
    # Do not fetch a promisor object or refresh a remote ref when checking identity.
    return subprocess.check_output(
        ["git", "--no-lazy-fetch", *args],
        cwd=site,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_OPTIONAL_LOCKS="0"),
    )


def _confirm(site, commit):
    for ref in ("HEAD", "refs/remotes/origin/gh-pages"):
        if _git(site, "rev-parse", "--verify", ref).decode().strip() != commit:
            raise ValueError(f"{ref} differs from the verified Pages commit")
    if Path(_git(site, "rev-parse", "--show-toplevel").decode().strip()).resolve() != site:
        raise ValueError("Supply the root of the Pages worktree")


def _tracked(site, commit):
    tracked = {}
    for record in _git(site, "ls-tree", "-r", "-z", commit).split(b"\0"):
        if not record:
            continue
        meta, name = record.split(b"\t", 1)
        mode, kind, oid = meta.split()
        if kind == b"blob" and mode in (b"100644", b"100755"):
            tracked[name.decode()] = oid.decode()
    return tracked


def _hash(path, blob=None):
    size = path.stat().st_size
    digest = hashlib.sha256()
    if blob:
        git_hash = hashlib.new("sha1" if len(blob) == 40 else "sha256")
        git_hash.update(f"blob {size}\0".encode())
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(block)
            if blob:
                git_hash.update(block)
    if blob and git_hash.hexdigest() != blob:
        raise ValueError(f"File differs from the Pages commit: {path.name}")
    return digest.hexdigest()


def _path(base, name):
    path = base / name
    if path.resolve() != path:
        raise ValueError(f"Refusing a linked or non-canonical path: {name}")
    return path


def _linked_blob(site, name):
    commit, path = name.removeprefix("resources/linked/").split("/", 1)
    return _git(site, "cat-file", "blob", f"{commit}:{path}")


def release(site, receipt):
    info = json.loads(receipt.read_bytes())
    commit = info["commit"]
    if not re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", commit):
        raise ValueError("Expected a full verified commit ID")
    _confirm(site, commit)
    tracked = _tracked(site, commit)
    source = OnlineGallery(site)
    rows, files, declared, refs = source._catalog(site)
    if not rows:
        raise ValueError("Refusing an empty gallery")
    linked = {}
    for row in rows.values():
        for item, key, expected in catalog_resources(row):
            relative = linked_resource(item[key])
            if relative:
                if not expected or relative in linked and linked[relative] != expected:
                    raise ValueError(f"Missing or inconsistent published hash: {relative}")
                linked[relative] = expected
            else:
                source._resource(item[key], files, declared, expected)
    # Include responsive preview variants, offline index, styles and local fonts.
    files.update(_relative(n) for n in refs if not n.startswith(("http://", "https://", "//")))
    files.update(n for n in UI_FILES if n in tracked)
    files.update(n for n in tracked if n.startswith(("card-previews/", "vendor/")))
    if any(row.get("editable") for row in rows.values()):
        files.update(
            n
            for n in tracked
            if (
                n.startswith(("figures/graphical-abstracts/", "review/graphical-abstracts/"))
                and n.endswith((".js", ".html", ".css", ".webp", ".jpg", ".png"))
            )
            or n == "about/assets/space-grotesk.woff2"
        )
    verified = info["files"]
    expected_file = receipt.with_name("page-hashes.json")
    if expected_file.is_file():
        expected = json.loads(expected_file.read_bytes())
        if expected != {name: entry["sha256"] for name, entry in verified.items()}:
            raise ValueError("Incomplete deployment receipt for this release")
    for key in ("index.html", "gallery.json"):
        if key not in verified:
            raise ValueError(f"Missing deployment verification for {key}")
    for name, entry in verified.items():
        if (
            not re.fullmatch("[0-9a-f]{64}", entry["sha256"])
            or str(entry.get("http", "")).partition(" ")[0] != "200"
        ):
            raise ValueError(f"Invalid Pages receipt: {name}")
        if _relative(name) != name or name not in tracked:
            raise ValueError(f"Unregistered release file: {name}")
        if name not in files and _hash(_path(site, name), tracked[name]) != entry["sha256"]:
            raise ValueError(f"Deployment receipt mismatch: {name}")
    sums = {}
    for name in sorted(files):
        if name not in tracked or _relative(name) != name:
            raise ValueError(f"Asset not tracked in the verified worktree: {name}")
        path = _path(site, name)
        actual = _hash(path, tracked[name])
        if declared.get(name, actual) != actual or verified.get(name, {}).get("sha256", actual) != actual:
            raise ValueError(f"Checksum mismatch: {name}")
        sums[name] = actual
    sizes = {name: (site / name).stat().st_size for name in sums}
    for name, expected in linked.items():
        # Separate gallery-resources commits are already present in the release repository.
        # Never resolve a mutable branch or contact the CDN during installation or retrieval.
        blob = _linked_blob(site, name)
        if hashlib.sha256(blob).hexdigest() != expected or name in tracked:
            raise ValueError(f"Invalid resource binding: {name}")
        sums[name] = expected
        sizes[name] = len(blob)
    pictures = {
        k: {field: [r[field], sums[_relative(r[field])]] for field in ("image", "thumbnail")}
        for k, r in rows.items()
    }
    return (
        {
            "schema": 1,
            "commit": commit,
            "gallery_sha256": sums["gallery.json"],
            "previews": pictures,
            "hashes": sums,
        },
        sizes,
        linked,
    )


def _mismatches(cache, sums):
    bad = []
    for name, digest in sums.items():
        path = _path(cache, _relative(name))
        if not path.is_file() or _hash(path) != digest:
            bad.append(name)
    return bad


def check_local(cache):
    """Check the installed snapshot without Git, a release worktree or any network access."""
    cache = Path(cache).resolve()
    manifest = installed_release(cache)
    if not manifest:
        raise ValueError(
            "No intact local release record. Install the verified release with --site and --apply."
        )
    bad = set(_mismatches(cache, manifest["hashes"]))
    affected = [
        key
        for key, fields in manifest["previews"].items()
        if any(_relative(raw) in bad for raw, digest in fields.values())
    ]
    if manifest != installed_release(cache):
        raise ValueError("The installed release changed during verification. Retry the check.")
    cards = len(manifest["previews"])
    return {
        "commit": manifest["commit"],
        "cards": cards,
        "complete_preview_pairs": cards - len(affected),
        "files": len(manifest["hashes"]),
        "missing_or_changed": sorted(bad),
        "affected_previews": affected,
        "status": "incomplete" if bad else "verified",
    }


def install(site, receipt, cache, *, apply=False):
    site, cache = Path(site).resolve(), Path(cache).absolute()
    if cache.resolve() != cache or (cache / ".sync.sqlite").is_symlink():
        raise ValueError("Refusing to install through a linked profile path")
    if site.is_relative_to(cache) or cache.is_relative_to(site):
        raise ValueError("The gallery cache and the release must be separate")
    manifest, sizes, linked = release(site, Path(receipt))
    data = json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode()
    revision = hashlib.sha256(data).hexdigest()
    sums = manifest["hashes"]
    store = OnlineGallery(cache)
    outputs = {LOCAL_RELEASE: data, ".revision": revision.encode()}

    def changed():
        assets = _mismatches(cache, sums)
        metadata = [
            n for n, b in outputs.items() if not (p := _path(cache, n)).is_file() or p.read_bytes() != b
        ]
        return assets, metadata

    assets, markers = changed()
    report = {
        "commit": manifest["commit"],
        "cards": len(manifest["previews"]),
        "files": len(sums),
        "linked_files": len(linked),
        "bytes": sum(sizes.values()),
        "changed_files": len(assets),
        "update_bytes": sum(sizes[n] for n in assets),
        "status": "pending" if assets or markers else "current",
    }
    if not apply or report["status"] == "current":
        return report
    with store._snapshot_lock(), tempfile.TemporaryDirectory(dir=cache, prefix=".install-") as tmp:
        stage = Path(tmp)
        assets, markers = changed()
        for name in assets:
            staged = stage / name
            staged.parent.mkdir(parents=True, exist_ok=True)
            if name in linked:
                staged.write_bytes(_linked_blob(site, name))
            else:
                shutil.copyfile(_path(site, name), staged)
            if _hash(staged) != sums[name]:
                raise ValueError(f"Staging failed verification: {name}")
        for name in markers:
            (stage / name).write_bytes(outputs[name])
        _confirm(site, manifest["commit"])

        # Existing gallery rollback covers assets, catalogue and revision together.
        def verify():
            if any(changed()):
                raise ValueError("Local verification failed. Retry the same release.")
            store._load()
            if store.revision != revision or set(store.rows) != set(manifest["previews"]):
                raise ValueError("The installed gallery did not reopen at the selected revision")

        store._publish(
            stage,
            sorted(assets, key=lambda n: n in ("gallery.json", "index.html")) + markers,
            verify=verify,
        )
    report["status"] = "installed"
    return report


def show_progress(count, total, failures):
    print(f"Gallery files checked {count}/{total}, failed {failures}", file=sys.stderr, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--index-only", action="store_true", help="Check the official index, without downloading any card files")
    source.add_argument("--download-all", action="store_true", help="Cache every official card asset for offline use. Rerun to resume.")
    source.add_argument("--site", type=Path, help="Verified local gh-pages checkout")
    source.add_argument(
        "--check-local", action="store_true", help="Check only installed files, without a checkout"
    )
    parser.add_argument(
        "--receipt", type=Path, help="Pages verification JSON, defaults to SITE/../verified-pages.json"
    )
    parser.add_argument(
        "--apply", action="store_true", help="Install after verification. The default only checks."
    )
    args = parser.parse_args()
    if args.check_local and (args.apply or args.receipt):
        parser.error("--check-local cannot be used with --apply or --receipt")
    profile = default_path().resolve()
    cache = profile.parent / "gallery" / profile.stem
    try:
        if args.download_all or args.index_only:
            if args.apply or args.receipt:
                parser.error("--apply and --receipt require --site")
            if (cache / LOCAL_RELEASE).exists():
                result = check_local(cache)
                print(json.dumps(result, indent=2))
                if result["status"] != "verified":
                    raise SystemExit(1)
                return
            store = OnlineGallery(cache)
            store.refresh_if_due(force=True, timeout=30)
            result = (store.download_all(progress=show_progress) if args.download_all else
                      {"status": "indexed", "cards": len(store.rows), "revision": store.revision})
            print(json.dumps(result, indent=2))
            if result.get("failed"):
                raise SystemExit(1)
            return
        if args.check_local:
            result = check_local(cache)
            print(json.dumps(result, indent=2))
            if result["status"] != "verified":
                raise SystemExit(1)
            return
        site = args.site.resolve()
        result = install(site, args.receipt or site.parent / "verified-pages.json", cache, apply=args.apply)
    except (ValueError, TypeError, OSError, HTTPException, KeyError, subprocess.CalledProcessError) as exc:
        parser.exit(2, f"Local gallery sync failed: {exc}\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
