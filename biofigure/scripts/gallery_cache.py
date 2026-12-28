"""Use a verified local release or a small catalogue with on-demand assets."""
import copy
import hashlib
from contextlib import closing, contextmanager
from html.parser import HTMLParser
from functools import lru_cache
from http.client import HTTPException
import json
import os
from pathlib import Path
import re
import sqlite3
import tempfile
import threading
import time
from urllib.error import HTTPError
from urllib.parse import quote, unquote, urlsplit
from urllib.request import Request, urlopen
from weakref import WeakValueDictionary


DEFAULT_BASE = "https://woyekun-cell.github.io/BioFigure/"
LOCAL_RELEASE = ".installed-gallery.json"


def installed_release(folder):
    """Use local fingerprints only while both the metadata and release match."""
    try:
        manifest = folder / LOCAL_RELEASE
        if not manifest.is_file() or manifest.is_symlink():
            return None
        raw = manifest.read_bytes()
        if hashlib.sha256(raw).hexdigest() != (folder / ".revision").read_text(encoding="ascii"):
            return None
        info = json.loads(raw)
        if (info["schema"] == 1 and isinstance(info["hashes"], dict) and isinstance(info["previews"], dict)
                and info["gallery_sha256"] == hashlib.sha256((folder / "gallery.json").read_bytes()).hexdigest()):
            return info
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return None


def local_only(cache):
    """Keep publisher installs and unmanaged local snapshots offline by default."""
    return (os.getenv("BIOFIGURE_OFFLINE") == "1"
            or (cache / LOCAL_RELEASE).exists()
            or ((cache / "gallery.json").is_file() and not (cache / ".http-validators.json").is_file()))


def preview_hash_prefix(relative):
    match = re.fullmatch(r"card-previews/([0-9a-f]{20})[.]webp", relative)
    return match[1] if match else None


SYNC_INTERVAL = 300
MAX_FILE_BYTES = 64 * 1024 * 1024
UI_FILES = (
    "atlas.js", "atlas.css", "showcase.js", "sky.js", "sky.css",
    "vendor/anime.umd.min.js",
)


class _Index(HTMLParser):
    def __init__(self):
        super().__init__()
        self.embedded = []
        self.references = set()
        self.capture = False
        self.seen_catalog = False
        self.catalog_source = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "script" and attrs.get("id") == "atlas-data":
            if self.seen_catalog:
                raise ValueError("The published index contains duplicate gallery data")
            self.seen_catalog = True
            self.catalog_source = attrs.get("data-catalog-src")
            self.capture = True
        value = None
        if tag == "script":
            value = attrs.get("src")
        elif tag == "link":
            value = attrs.get("href")
        if value:
            self.references.add(urlsplit(value).path.removeprefix("./"))

    def handle_endtag(self, tag):
        if tag == "script":
            self.capture = False

    def handle_data(self, data):
        if self.capture:
            self.embedded.append(data)


@lru_cache(maxsize=2)
def _parse_index(text):
    index = _Index()
    index.feed(text)
    return index


_SIMPLE_PATH = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9_.-]*(?:/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*")


def _relative(value):
    if not isinstance(value, str) or not value or value != value.strip():
        raise ValueError("Expected a relative public gallery path")
    return _relative_text(value)


@lru_cache(maxsize=16384)
def _relative_text(value):
    # Cache only string validation. Every filesystem read still checks its actual target.
    if _SIMPLE_PATH.fullmatch(value):
        return value
    parsed = urlsplit(value)
    if parsed.scheme or parsed.netloc or parsed.query or parsed.fragment:
        raise ValueError("Expected a relative public gallery path")
    decoded = unquote(parsed.path, errors="strict")
    if (re.search(r"[\x00-\x1f\x7f]", value) or decoded.startswith("/") or "\\" in decoded or unquote(decoded) != decoded
            or any(ord(c) < 32 or ord(c) == 127 for c in decoded)
            or any(not part or part.startswith(".") for part in decoded.split("/"))):
        raise ValueError("The gallery path is outside the public file list")
    return decoded


def linked_resource(url):
    """Map only this project's immutable GitHub / CDN URLs to local filenames."""
    match = re.fullmatch(
        r"https://(?:raw\.githubusercontent\.com/Woyekun-cell/BioFigure/|"
        r"cdn\.jsdelivr\.net/gh/Woyekun-cell/BioFigure@)([0-9a-f]{40})/(.+)", url or "")
    if match:
        return f"resources/linked/{match[1]}/{_relative(match[2])}"
    return None


def catalog_resources(row):
    for items in row.get("resources", {}).values():
        for item in items:
            yield item, "url", item.get("sha256")
    if isinstance(row.get("png"), dict) and row["png"].get("url"):
        yield row["png"], "url", row["png"].get("sha256")
    if row.get("pdf"):
        yield row, "pdf", row.get("pdf_sha256")
    editable = row.get("editable") or {}
    for key in ("svg", "pptx", "drawio", "original", "attribution", "collection_pptx"):
        if editable.get(key):
            yield editable, key, editable.get(key + "_sha256")


def _open_download(request, timeout):
    """Retry a transient upstream failure only for pinned GitHub resources."""
    pinned = urlsplit(request.full_url).netloc == 'raw.githubusercontent.com'
    for attempt in range(3):
        try:
            return urlopen(request, timeout=timeout)
        except HTTPError as exc:
            if not pinned or exc.code not in (502, 503, 504) or attempt == 2:
                raise
            exc.close()
            time.sleep(0.5 * (2 ** attempt))


class OnlineGallery:
    def __init__(self, cache: Path, base=DEFAULT_BASE):
        self.cache = Path(cache).expanduser().resolve()
        self.base = base.rstrip("/") + "/"
        origin = urlsplit(self.base)
        if origin.scheme not in ("https", "http") or not origin.netloc or origin.query or origin.fragment or origin.username:
            raise ValueError("Expected an HTTP(S) gallery base URL")
        self.allowed = set()
        self.rows = {}
        self.warnings = []
        self._hashes = {}
        self._lock = threading.RLock()
        self._downloads = WeakValueDictionary()
        self.revision = None
        self._revision_time = 0

    def _local(self, relative):
        target = (self.cache / relative).resolve()
        if not target.is_relative_to(self.cache):
            raise ValueError("The gallery path escapes its cache")
        return target

    @contextmanager
    def _snapshot_lock(self):
        """Serialize publication and reads across gallery-web and CLI processes on this profile."""
        self.cache.mkdir(parents=True, exist_ok=True)
        with self._lock, closing(sqlite3.connect(self._local(".sync.sqlite"), timeout=30)) as db, db:
            db.execute("BEGIN EXCLUSIVE")
            db.execute("CREATE TABLE IF NOT EXISTS checks (id INTEGER PRIMARY KEY, checked REAL, offline INTEGER)")
            yield db

    def _adopt_published(self):
        marker = self._local(".revision")
        if marker.is_file() and marker.read_text(encoding="ascii") != self.revision:
            self._load()

    def catalog(self):
        """Return the catalogue and its revision from the same committed snapshot."""
        with self._snapshot_lock():
            self._adopt_published()
            data = json.loads(self._local("gallery.json").read_text(encoding="utf-8"))
            if self.rows:
                # Keep the public file byte-identical. Only the local view resolves pinned URLs.
                data["figures"] = copy.deepcopy(list(self.rows.values()))
            if "figures/graphical-abstracts/index.html" in self.allowed:
                data["local_editable"] = True
            data["gallery_revision"] = self.revision
            return data

    def _download(self, relative, destination, expected=None, timeout=30, validators=None):
        base_url = self.base
        if relative.startswith("resources/linked/"):
            # No arbitrary remote URLs, branch names, or unverified external files.
            token, _, path = relative[len("resources/linked/"):].partition("/")
            if not expected or not re.fullmatch(r"[0-9a-f]{40}", token):
                raise ValueError("Unverified linked gallery file")
            base_url = f"https://raw.githubusercontent.com/Woyekun-cell/BioFigure/{token}/"
            relative = _relative(path)
        url = base_url + quote(relative, safe="/")
        destination.parent.mkdir(parents=True, exist_ok=True)
        temporary = None
        try:
            headers = {"User-Agent": "BioFigure gallery cache", "Cache-Control": "no-cache"}
            if validators:
                for key, value in zip(("If-None-Match", "If-Modified-Since"), validators):
                    if isinstance(value, str) and value and not re.search(r"[\r\n]", value):
                        headers[key] = value
            request = Request(url, headers=headers)
            with _open_download(request, timeout) as response:
                final, base = urlsplit(response.geturl()), urlsplit(base_url)
                if ((final.scheme, final.netloc) != (base.scheme, base.netloc)
                        or not unquote(final.path).startswith(unquote(base.path))):
                    raise ValueError("The gallery download redirected outside its public site")
                _relative(unquote(final.path)[len(unquote(base.path)):])
                length = response.headers.get("Content-Length")
                expected_length = int(length) if length and length.isdigit() else None
                if expected_length is not None and expected_length > MAX_FILE_BYTES:
                    raise ValueError("Public gallery files must be at most 64 MiB")
                with tempfile.NamedTemporaryFile(prefix=".download-", dir=destination.parent, delete=False) as output:
                    temporary = Path(output.name)
                    total = 0
                    digest = hashlib.sha256()
                    while chunk := response.read(1024 * 1024):
                        total += len(chunk)
                        if total > MAX_FILE_BYTES:
                            raise ValueError("Public gallery files must be at most 64 MiB")
                        output.write(chunk)
                        digest.update(chunk)
                if expected_length is not None and total != expected_length:
                    raise ValueError("The public gallery download is incomplete")
                prefix = preview_hash_prefix(relative)
                if prefix and not digest.hexdigest().startswith(prefix):
                    raise ValueError("Preview bytes do not match their content address")
                if expected and digest.hexdigest() != expected:
                    raise ValueError("The public gallery file does not match its published SHA-256")
                validators = (response.headers.get("ETag"), response.headers.get("Last-Modified"))
            temporary.replace(destination)
            return validators
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)

    def _resource(self, value, allowed, hashes, expected=None):
        parsed = urlsplit(value) if isinstance(value, str) and ":" in value else None
        if parsed and parsed.scheme in ("https", "http") and parsed.netloc:
            return None
        relative = _relative(value)
        if expected is not None:
            if not isinstance(expected, str) or not re.fullmatch(r"[a-fA-F0-9]{64}", expected):
                raise ValueError("Invalid published SHA-256 for a gallery resource")
            expected = expected.lower()
            if relative in hashes and hashes[relative] != expected:
                raise ValueError("Conflicting hashes for a gallery resource")
            hashes[relative] = expected
        allowed.add(relative)
        return relative

    def _catalog(self, folder):
        folder = folder.resolve()
        for name in ("gallery.json", "index.html"):
            if not (folder / name).resolve().is_relative_to(folder):
                raise ValueError("The gallery metadata leaves its cache")
        catalog = json.loads((folder / "gallery.json").read_text(encoding="utf-8"))
        index = _parse_index((folder / "index.html").read_text(encoding="utf-8"))
        embedded = "".join(index.embedded).strip()
        if index.catalog_source is None:
            matches_catalog = bool(embedded) and json.loads(embedded) == catalog
        else:
            matches_catalog = index.catalog_source == "gallery.json" and not embedded
        if not matches_catalog:
            raise ValueError("The published gallery index and gallery.json differ. Retry after deployment completes.")
        rows = catalog.get("figures") if isinstance(catalog, dict) else None
        if not isinstance(rows, list) or any(not isinstance(row, dict) or not isinstance(row.get("id"), str)
                                             or row["id"].startswith("image-") for row in rows):
            raise ValueError("The published gallery contains invalid figure records")
        by_id = {row["id"]: row for row in rows}
        if len(by_id) != len(rows):
            raise ValueError("The published gallery contains duplicate figure IDs")
        allowed, hashes = {"gallery.json", "index.html"}, {}
        for row in rows:
            resources = row.get("resources", {})
            if (not isinstance(resources, dict)
                    or not isinstance(row.get("editable") or {}, dict)
                    or any(not isinstance(items, list) or any(not isinstance(item, dict)
                           or not isinstance(item.get("url"), str) for item in items)
                           for items in resources.values())):
                raise ValueError("Invalid gallery resources")
            for field in ("image", "thumbnail"):
                relative = self._resource(row.get(field), allowed, hashes, row.get(field + "_sha256"))
                if relative is None:
                    raise ValueError("Figure previews must use relative public gallery paths")
            for item, key, digest in catalog_resources(row):
                self._resource(item[key], allowed, hashes, digest)
        return by_id, allowed, hashes, index.references

    def _link_resources(self, rows, allowed, hashes):
        # Only rewrite the in-memory view. Keep gallery.json identical to Pages.
        for row in rows.values():
            for item, key, digest in catalog_resources(row):
                relative = linked_resource(item[key])
                if relative and digest:
                    self._resource(relative, allowed, hashes, digest)
                    item[key] = relative

    def load(self) -> Path:
        """Read the existing local catalogue without refreshing any cached file."""
        if not self.cache.is_dir():
            raise FileNotFoundError("No local gallery snapshot is available")
        with self._snapshot_lock():
            return self._load()

    def _load(self) -> Path:
        rows, allowed, hashes, references = self._catalog(self.cache)
        for name in UI_FILES:
            if self._local(name).is_file():
                allowed.add(name)
            elif name in references:
                raise FileNotFoundError(f"The local gallery is missing a required UI file: {name}")
        local = installed_release(self.cache)
        if local:
            for row in rows.values():
                for item, key, expected in catalog_resources(row):
                    relative = linked_resource(item[key])
                    if relative and expected and local["hashes"].get(relative) == expected:
                        item[key] = relative
            # Include the HTML dependencies, responsive previews, PNGs and bound resources.
            for name, digest in local["hashes"].items():
                allowed.add(_relative(name))
                hashes.setdefault(name, digest)
        elif not (self.cache / LOCAL_RELEASE).exists():
            self._link_resources(rows, allowed, hashes)
        self.rows, self.allowed, self._hashes = rows, allowed, hashes
        self.warnings = []
        revision_file = self._local(".revision")
        if revision_file.is_file():
            self.revision = revision_file.read_text(encoding="ascii")
            self._revision_time = revision_file.stat().st_mtime_ns
        else:
            # A pre-revision installation can still have a complete, valid offline snapshot.
            self.revision = hashlib.sha256(self._local("gallery.json").read_bytes()).hexdigest()
            self._revision_time = 0
        return self.cache

    def prepare(self, *, only_if_changed=False, timeout=30) -> Path:
        with self._snapshot_lock() as db:
            if only_if_changed:
                self._adopt_published()
            path = self._prepare(only_if_changed, timeout)
            db.execute("INSERT OR REPLACE INTO checks VALUES (1, ?, 0)", (time.time(),))
            return path

    def refresh_if_due(self, *, force=False, timeout=5):
        """Share recent checks across launches and retain the last validated snapshot offline."""
        with self._snapshot_lock() as db:
            try:
                self._adopt_published()
                if self.revision is None and (self.cache / "gallery.json").is_file():
                    self._load()
            except (ValueError, OSError):
                self.revision, self.rows, self.allowed = None, {}, set()
            last = db.execute("SELECT checked, offline FROM checks WHERE id=1").fetchone()
            if last and not force and 0 <= time.time() - last[0] < (60 if last[1] else SYNC_INTERVAL):
                if self.revision or last[1]:
                    return "offline" if last[1] else "recent"
            try:
                self._prepare(only_if_changed=True, timeout=timeout)
            except (OSError, ValueError, HTTPException) as error:
                if force:
                    raise
                self.warnings = [str(error)]
                db.execute("INSERT OR REPLACE INTO checks VALUES (1, ?, 1)", (time.time(),))
                return "offline"
            db.execute("INSERT OR REPLACE INTO checks VALUES (1, ?, 0)", (time.time(),))
            return "checked"

    def _prepare(self, only_if_changed, timeout):
        self.cache.mkdir(parents=True, exist_ok=True)
        warnings = []
        with tempfile.TemporaryDirectory(prefix=".refresh-", dir=self.cache) as staging:
            stage = Path(staging)
            if (self.cache / LOCAL_RELEASE).exists():
                # All publishers hold _snapshot_lock. Never downgrade an installed release
                # to the legacy two-file catalogue, even after an explicit remote check.
                local = installed_release(self.cache)
                if not local:
                    raise ValueError("Local gallery metadata is damaged. Repair with gallery-sync.")
                for name in ("gallery.json", "index.html"):
                    self._download(name, stage / name, timeout=timeout)
                    if hashlib.sha256((stage / name).read_bytes()).hexdigest() != local["hashes"][name]:
                        raise ValueError("Published gallery differs. Use gallery-sync for the verified release.")
                return self._load()
            fingerprint = hashlib.sha256()
            previous = {}
            header_file = self._local(".http-validators.json")
            if self.revision and only_if_changed and header_file.is_file():
                try:
                    saved = json.loads(header_file.read_text(encoding="utf-8"))
                    stored = saved.get("headers")
                    if saved.get("revision") == self.revision and isinstance(stored, dict):
                        previous = {name: values for name, values in stored.items()
                                    if isinstance(values, list) and len(values) == 2
                                    and all(v is None or isinstance(v, str) for v in values)}
                except (ValueError, KeyError, AttributeError):
                    pass
            headers = {}
            for name in ("gallery.json", "index.html"):
                try:
                    validators = self._download(name, stage / name, timeout=timeout, validators=previous.get(name))
                except HTTPError as error:
                    error.close()
                    if error.code != 304 or not any(previous.get(name, [])):
                        raise
                    os.link(self._local(name), stage / name)
                    validators = previous[name]
                headers[name] = validators
                fingerprint.update((stage / name).read_bytes())
                fingerprint.update(json.dumps(validators).encode())
            revision = fingerprint.hexdigest()
            by_id, allowed, hashes, references = self._catalog(stage)
            self._link_resources(by_id, allowed, hashes)
            if only_if_changed and revision == self.revision:
                if not previous:
                    (stage / ".http-validators.json").write_text(json.dumps({"revision": revision, "headers": headers}))
                    (stage / ".http-validators.json").replace(header_file)
                return self.cache
            for name in UI_FILES:
                try:
                    self._download(name, stage / name, timeout=timeout)
                except HTTPError as error:
                    error.close()
                    if error.code != 404 or name in references:
                        raise
                    warnings.append(f"Published gallery file returned HTTP 404 and is not referenced by index.html: {name}")
                    continue
                allowed.add(name)
            changed = revision != self.revision
            updates = sorted(allowed.intersection({"gallery.json", "index.html", *UI_FILES}))
            (stage / ".http-validators.json").write_text(json.dumps({"revision": revision, "headers": headers}))
            updates.append(".http-validators.json")
            if changed:
                (stage / ".revision").write_text(revision, encoding="ascii")
                updates.append(".revision")
            self._publish(stage, updates)
            if changed:
                self.revision = revision
                self._revision_time = self._local(".revision").stat().st_mtime_ns
            self.rows, self.allowed, self._hashes = by_id, allowed, hashes
            self.warnings = warnings
        return self.cache

    def _publish(self, stage, updates, *, verify=None):
        backups = {}
        for index, relative in enumerate(updates):
            target = self._local(relative)
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.is_file():
                backup = stage / f".previous-{index}"
                os.link(target, backup)
                backups[relative] = backup
        installed = []
        try:
            for relative in updates:
                (stage / relative).replace(self._local(relative))
                installed.append(relative)
            if verify:
                verify()
        except (Exception, KeyboardInterrupt):
            for relative in reversed(installed):
                if relative in backups:
                    backups[relative].replace(self._local(relative))
                else:
                    self._local(relative).unlink(missing_ok=True)
            raise

    def ensure(self, path, *, allow_stale=False, download=True, timeout=30) -> Path:
        relative = _relative(path)
        with self._lock:
            file_lock = self._downloads.get(relative)
            if file_lock is None:
                file_lock = self._downloads[relative] = threading.Lock()
        with file_lock:
            return self._ensure(relative, allow_stale, download, timeout)

    def _cached_file_is_current(self, relative, target, expected):
        if not target.is_file():
            return False
        if not expected and (prefix := preview_hash_prefix(relative)):
            return hashlib.sha256(target.read_bytes()).hexdigest().startswith(prefix)
        if not expected:
            return (relative in ("gallery.json", "index.html", *UI_FILES)
                    or target.stat().st_mtime_ns >= self._revision_time)
        with target.open("rb") as source:
            digest = hashlib.sha256()
            while chunk := source.read(1024 * 1024):
                digest.update(chunk)
            return digest.hexdigest() == expected

    def _ensure(self, relative, allow_stale, download, timeout):
        for _ in range(2):
            with self._snapshot_lock():
                self._adopt_published()
                if relative not in self.allowed:
                    raise FileNotFoundError("The file is not in the current public gallery")
                revision = self.revision
                target = self._local(relative)
                expected = self._hashes.get(relative)
                if self._cached_file_is_current(relative, target, expected):
                    return target
                if not download:
                    raise FileNotFoundError("No current local copy of the requested gallery file")

            # Network I/O for one asset must not block other files or a catalogue refresh.
            with tempfile.TemporaryDirectory(prefix=".asset-", dir=self.cache) as staging:
                staged = Path(staging) / "asset"
                failure = None
                try:
                    self._download(relative, staged, expected, timeout=timeout)
                except (OSError, ValueError, HTTPException) as error:
                    failure = error
                with self._snapshot_lock():
                    self._adopt_published()
                    if self.revision != revision or self._hashes.get(relative) != expected:
                        continue
                    if relative not in self.allowed:
                        raise FileNotFoundError("The file is not in the current public gallery")
                    target = self._local(relative)
                    if self._cached_file_is_current(relative, target, expected):
                        return target
                    if failure is not None:
                        if allow_stale and isinstance(failure, OSError) and not expected and target.is_file():
                            return target
                        raise failure
                    target.parent.mkdir(parents=True, exist_ok=True)
                    staged.replace(target)
                    return target
        raise OSError("The gallery changed while the file was downloading. Retry the request.")

    def download_all(self, *, progress=None):
        """Cache each unique card asset. Reuse successful files when resuming."""
        from concurrent.futures import ThreadPoolExecutor
        with self._snapshot_lock():
            self._adopt_published()
            revision = self.revision
            files = sorted(self.allowed.difference({"index.html", "gallery.json", *UI_FILES}))
            if not self.rows or not revision:
                raise ValueError("No gallery to download")
        def fetch(name):
            try:
                self.ensure(name)
            except (OSError, ValueError, HTTPException) as error:
                if isinstance(error, HTTPError):
                    error.close()
                return {"path": name, "error": str(error)}
        failures = []
        with ThreadPoolExecutor(max_workers=4) as pool:
            for count, error in enumerate(pool.map(fetch, files), 1):
                if error:
                    failures.append(error)
                if progress and (count % 100 == 0 or count == len(files)):
                    progress(count, len(files), len(failures))
        with self._snapshot_lock():
            self._adopt_published()
            if revision != self.revision:
                raise ValueError("The catalogue changed during download. Run --download-all again to resume.")
        return {"status": "incomplete" if failures else "cached", "cards": len(self.rows),
                "assets": len(files), "available": len(files) - len(failures), "failed": failures}

    def ensure_figures(self, ids):
        if not isinstance(ids, list) or any(not isinstance(key, str) or key not in self.rows for key in ids):
            raise ValueError("Choose references from the current atlas")
        for key in dict.fromkeys(ids):
            row = self.rows[key]
            for field in ("image", "thumbnail", "pdf"):
                if value := row.get(field):
                    if urlsplit(value).scheme not in ("https", "http"):
                        self.ensure(value)
            for resources in row.get("resources", {}).values():
                for resource in resources:
                    parsed = urlsplit(resource["url"])
                    if parsed.scheme not in ("https", "http"):
                        self.ensure(resource["url"])
