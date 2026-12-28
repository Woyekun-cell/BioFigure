"""Place finished single-page PDF panels on a millimetre grid, without rasterizing."""
import argparse
import json
import math
from io import BytesIO
from pathlib import Path

try:
    from pypdf import PdfReader, PdfWriter, Transformation
    from pypdf.errors import PdfReadError
except ImportError:
    raise SystemExit("PDF assembly needs pypdf >= 4. Use the source plotting backend if unavailable.")

PT_PER_MM = 72 / 25.4


def number(value, label):
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError(f"{label} must be a finite number")
    return value


def check_equal_panels(groups, placed):
    """Compare only declared peer panels. These are page boxes, not internal axis bounds."""
    if not isinstance(groups, list):
        raise ValueError("equal_panels must be a list of rows or columns")
    for group in groups:
        if not isinstance(group, dict) or group.get("direction") not in ("row", "column"):
            raise ValueError("Declare equal panels as a row or column")
        ids = group.get("ids")
        if (not isinstance(ids, list) or len(ids) < 2
                or not all(isinstance(i, str) and i in placed for i in ids) or len(set(ids)) != len(ids)):
            raise ValueError("Use two or more distinct, existing panel IDs per group")
        axis = 0 if group["direction"] == "row" else 1
        cross = 1 - axis
        boxes = sorted((placed[i] for i in ids), key=lambda box: box[axis])
        measures = {
            "start edge": [b[cross] for b in boxes],
            "end edge": [b[cross+2] for b in boxes],
            "width": [b[2] - b[0] for b in boxes],
            "height": [b[3] - b[1] for b in boxes],
            "gutter": [b[axis] - a[axis+2] for a, b in zip(boxes, boxes[1:])],
        }
        for label, values in measures.items():
            spread = (max(values) - min(values)) * PT_PER_MM
            if spread > 1.5 + 1e-6:
                raise ValueError(f"{ids}: {label} spread {spread:.3f} pt exceeds 1.5 pt")
        print(f"{ids}: equal page boxes and gaps within 1.5 pt")


def assemble(spec_path, output):
    plan = json.loads(spec_path.read_text(encoding="utf-8"))
    width, height = [number(v, "canvas_mm") for v in plan["canvas_mm"]]
    if min(width, height) <= 0 or not plan["panels"]:
        raise ValueError("Expected a positive canvas and at least one panel")
    writer = PdfWriter()
    canvas = writer.add_blank_page(width * PT_PER_MM, height * PT_PER_MM)
    placed = {}
    for panel in plan["panels"]:
        key = panel["id"]
        if not isinstance(key, str) or not key.strip() or key in placed:
            raise ValueError(f"Missing or duplicate panel ID: {key}")
        source = spec_path.parent / panel["pdf"]
        reader = PdfReader(source)
        if reader.is_encrypted or len(reader.pages) != 1:
            raise ValueError(f"{key}: supply an unencrypted, single-page PDF")
        page = reader.pages[0]
        if page.get("/Annots"):
            raise ValueError(f"{key}: export annotations as visible page content before assembly")
        if page.rotation:
            page.transfer_rotation_to_content()
        box = page.cropbox
        x, y, w = [number(panel[name], name) for name in ("x_mm", "y_mm", "width_mm")]
        if min(float(box.width), float(box.height), w) <= 0:
            raise ValueError(f"{key}: invalid crop box or target width")
        h = w * float(box.height) / float(box.width)
        right, bottom = x + w, y + h
        if min(x, y) < 0 or right > width + 1e-6 or bottom > height + 1e-6:
            raise ValueError(f"{key}: outside canvas ({w:.2f} x {h:.2f} mm)")
        for other, (l, t, r, b) in placed.items():
            if min(right, r) - max(x, l) > 1e-6 and min(bottom, b) - max(y, t) > 1e-6:
                raise ValueError(f"{key}: overlaps {other}")
        placed[key] = (x, y, right, bottom)
        scale = w * PT_PER_MM / float(box.width)
        transform = (Transformation().translate(-float(box.left), -float(box.bottom))
                     .scale(scale).translate(x * PT_PER_MM, (height - bottom) * PT_PER_MM))
        canvas.merge_transformed_page(page, transform)
        print(f"{key}: {w:.2f} x {h:.2f} mm, source lettering x {scale / page.user_unit:.3f}")
    check_equal_panels(plan.get("equal_panels", []), placed)
    # Prepare the entire PDF before acquiring a new destination.
    stream = BytesIO()
    writer.write(stream)
    with output.open("xb") as destination:
        try:
            destination.write(stream.getbuffer())
        except OSError:
            destination.close()
            output.unlink(missing_ok=True)
            raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("plan", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        assemble(args.plan, args.output)
    except (OSError, ValueError, KeyError, TypeError, PdfReadError) as error:
        parser.exit(1, f"{error}\n")
