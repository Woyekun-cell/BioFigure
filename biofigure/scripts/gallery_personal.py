"""Expose explicitly collected images to the loopback gallery."""

from contextlib import closing
from io import BytesIO
from pathlib import Path
import re
import sqlite3
import tempfile

from personal_style import collect, connect, list_references

ROWS_CATEGORY = "personal"
MAX_UPLOAD_BYTES = 20 * 1024 * 1024
MAX_UPLOAD_PIXELS = 40_000_000
MAX_AGENT_IMAGE_BYTES = 5_000_000  # See agent_api._image_data.
UPLOAD_FORMATS = {"image/png": "PNG", "image/jpeg": "JPEG", "image/webp": "WEBP"}
STORED_EXTENSIONS = (".png", ".jpg", ".webp", ".tiff")
IMAGE_ID = re.compile(r"image-([0-9a-f]{64})")


def _assets(profile):
    return profile.with_name(profile.name + ".images")


def _stored_image(profile, ident, recorded_path):
    match = IMAGE_ID.fullmatch(ident)
    if match is None:
        raise FileNotFoundError("Unknown personal image")
    assets = _assets(profile)
    path = Path(recorded_path)
    digest = match.group(1)
    if (path.parent != assets or path.stem != digest or path.suffix not in STORED_EXTENSIONS
            or assets.is_symlink() or path.is_symlink() or not path.is_file()):
        raise FileNotFoundError("The personal image is missing")
    return path


def safe_personal_image(profile, ident):
    """Find a single personal image by ID, never by client-supplied path."""
    profile = Path(profile).resolve()
    if not isinstance(ident, str) or not IMAGE_ID.fullmatch(ident) or not profile.is_file():
        raise FileNotFoundError("Unknown personal image")
    with closing(sqlite3.connect(profile.as_uri() + "?mode=ro", uri=True, timeout=2)) as db:
        if not db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='figures'").fetchone():
            raise FileNotFoundError("Unknown personal image")
        record = db.execute("SELECT image FROM figures WHERE id=?", (ident,)).fetchone()
    if record is None:
        raise FileNotFoundError("Unknown personal image")
    return _stored_image(profile, ident, record[0])


def _title(text):
    clean = re.sub(r"[\x00-\x1f\x7f]", " ", text)
    return " ".join(clean.split())[:140].strip() or "Personal figure"


def _basename(name):
    return name.replace("\\", "/").rsplit("/", 1)[-1]


def personal_rows(profile):
    """Build local cards from the existing personal SQLite library."""
    profile = Path(profile).resolve()
    rows = []
    for entry in list_references(profile):
        ident = entry["id"]
        try:
            path = _stored_image(profile, ident, entry["image"])
        except FileNotFoundError:
            continue
        title = _title(entry["title"])
        image_url = "api/personal/" + ident
        rows.append({
            "id": ident,
            "title": {"en": title, "zh": title},
            "chart": {"en": title, "zh": title},
            "intro": {"en": "Personal reference image.", "zh": "本机导入的参考图。"},
            "category": ROWS_CATEGORY,
            "categories": [ROWS_CATEGORY],
            "image": image_url,
            "thumbnail": image_url,
            "filename": (_basename(title).strip(" .") or "BioFigure") + path.suffix,
            "packages": [],
            "resources": {"code": [], "data": []},
            "personal": True,
            "starred": bool(entry["starred"]),
        })
    return rows


def import_personal(profile, filename, mime, data):
    """Validate and store an explicitly uploaded still image in a private profile."""
    from PIL import Image

    if not 0 < len(data) <= MAX_UPLOAD_BYTES:
        raise ValueError("Choose an image of at most 20 MiB")
    expected = UPLOAD_FORMATS.get(mime)
    if expected is None:
        raise ValueError("Choose a PNG, JPEG or WebP image")
    profile = Path(profile).resolve()
    if _assets(profile).is_symlink():
        raise ValueError("The personal image directory must be inside this profile")
    title = _title(Path(_basename(filename)).stem)
    try:
        with Image.open(BytesIO(data)) as image:
            if image.format != expected:
                raise ValueError("The image contents must match the selected file type")
            if not 0 < image.width * image.height <= MAX_UPLOAD_PIXELS:
                raise ValueError("The image may contain at most 40 million pixels")
            if getattr(image, "is_animated", False):
                raise ValueError("Choose a still image")
        with tempfile.TemporaryDirectory(prefix="biofigure-import-") as directory:
            path = Path(directory) / "upload"
            path.write_bytes(data)
            with closing(connect(profile)) as db:
                ident = collect(db, path, title=title)
                stored_title = db.execute("SELECT title FROM figures WHERE id=?", (ident,)).fetchone()[0]
    except (OSError, SyntaxError, Image.DecompressionBombError) as error:
        if isinstance(error, OSError) and error.errno is not None:
            raise
        raise ValueError("The image could not be read. Choose a valid PNG, JPEG or WebP.") from error
    return {"id": ident, "title": _title(stored_title)}


def personal_preview(image: Path, folder: Path) -> Path:
    """Use the original when supported, or write a bounded WebP task preview."""
    from PIL import Image, ImageOps

    if image.suffix != ".tiff" and image.stat().st_size <= MAX_AGENT_IMAGE_BYTES:
        return image
    with Image.open(image) as original, BytesIO() as output:
        preview = ImageOps.exif_transpose(original)
        preview.thumbnail((1500, 1500), Image.Resampling.LANCZOS)
        preview = preview.convert("RGBA" if "A" in preview.getbands() or "transparency" in preview.info else "RGB")
        preview.save(output, format="WEBP", quality=90)
        if output.tell() > MAX_AGENT_IMAGE_BYTES:
            raise ValueError("The personal image preview is too large to attach")
        data = output.getvalue()
    target = folder / ("personal-" + image.stem + ".webp")
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=folder, delete=False) as handle:
            temporary = Path(handle.name)
            handle.write(data)
        temporary.replace(target)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return target
