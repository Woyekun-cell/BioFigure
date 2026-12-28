"""Compose a matched PyMOL overview and re-rendered detail. Requires reportlab, pypdf and pdftoppm."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
import subprocess


def assemble(args):
    from pypdf import PdfReader, PdfWriter, Transformation
    from reportlab.lib.units import mm
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.pdfgen.canvas import Canvas

    scene = json.loads(args.scene.read_text(encoding="utf-8"))
    if "detail" not in scene:
        raise ValueError("Use biofigure structure --zoom for the source panels.")
    stem = args.preset or scene["primary_preset"]
    if stem not in {"baker", "macaron", "lab", "paper"} or stem not in scene["presets"]:
        raise ValueError("Select a preset present in the scene.")
    if args.out.exists() or args.out.is_symlink() or not 72 <= args.dpi <= 1200:
        raise ValueError("Specify a new output folder and a preview DPI between 72 and 1200.")
    detail = scene["detail"]
    w, h = scene["pixels"]
    if not (0.55 <= h / w <= 1.5):
        raise ValueError("For a horizontal pair, use panels with height:width between 0.55 and 1.5.")
    width = 75 * mm
    height = width * h / w
    pad, left, right = 8 * mm, 1 * mm, 86 * mm
    page_size = (183 * mm, height + 2 * pad)
    writer = PdfWriter()
    page = writer.add_blank_page(*page_size)
    for name, x in [(stem, left), (stem + "-detail", right)]:
        fn = name + ".pdf"
        raw = (args.scene.parent/fn).read_bytes()
        if hashlib.sha256(raw).hexdigest() != scene["sha256"][fn]:
            raise ValueError(f"Panel differs from scene.json: {fn}")
        panel = PdfReader(BytesIO(raw)).pages[0]
        scale = width / float(panel.mediabox.width)
        if abs(float(panel.mediabox.height) * scale - height) > 0.5:
            raise ValueError("Panel aspect ratio differs from the rendered pixels.")
        page.merge_transformed_page(panel, Transformation().scale(scale).translate(x, pad))

    buf = BytesIO()
    c = Canvas(buf, pagesize=page_size)
    c.setStrokeColorRGB(0.10, 0.10, 0.12)
    c.setLineWidth(0.5)
    x0, y0, x1, y1 = detail["overview_rect_px"]
    if not (0 <= x0 < x1 <= w and 0 <= y0 < y1 <= h):
        raise ValueError("Inset extends beyond the overview. Use a wider view or a narrower selection.")
    x0, x1 = [left + x * width/w for x in (x0, x1)]
    y0, y1 = [pad + height*(1-y/h) for y in (y0, y1)]
    c.rect(x0, y1, x1-x0, y0-y1)
    c.rect(right, pad, width, height)
    c.setLineWidth(0.40)
    c.line(x1, y0, right, pad+height)
    c.line(x1, y1, right, pad)

    labels, used = [], set()
    if args.label:
        if not args.font.is_file():
            raise ValueError("Use --font /path/to/Arial.ttf.")
        pdfmetrics.registerFont(TTFont("Arial", str(args.font)))
        c.setFont("Arial", 7)
    for key, side in args.label:
        if key in used or key not in detail["marks"] or side not in ("top","bottom","right"):
            raise ValueError("Specify each focus key or 'component' once, followed by top, bottom or right.")
        used.add(key)
        if key == "component":
            label = args.component_name or scene["layers"]["component"]["resn"]
        else:
            res = scene["layers"]["focus"][key]
            label = res["resn"].title() + res["resi"]
            if len(scene["chains"]) > 1:
                label = res["chain"] + " " + label
        px, py = detail["marks"][key]["ends_px"][side]
        x, y = right + width * px/w, pad + height*(1-py/h)
        tw = pdfmetrics.stringWidth(label, "Arial", 7)
        if side == "right":
            tx, ty = right + width + 3*mm, y-2.4
            line = (tx-mm, y, x + 2.1*mm, y)
        else:
            upper = side == "top"
            tx, ty = x-tw/2, (pad + height + 2.6*mm if upper else pad - 4.5*mm)
            line = (x, ty-0.9*mm if upper else ty+2.6*mm, x, y+(2.1 if upper else -2.1)*mm)
        rect = (tx, ty-2, tx+tw, ty+7)
        if (rect[0] < 0 or rect[1] < 0 or rect[2] > page_size[0] or rect[3] > page_size[1] or
                any(not (rect[2]+2 < a or rect[0] > d+2 or rect[3]+2 < b or rect[1] > e+2)
                    for a,b,d,e in labels)):
            raise ValueError(f"Insufficient space for {label}. Use another label side or shorten the text.")
        labels.append(rect)
        c.setLineWidth(.40)
        c.line(*line)
        c.drawString(tx, ty, label)
    c.showPage()
    c.save()
    page.merge_page(PdfReader(buf).pages[0])
    result = BytesIO()
    writer.write(result)
    png = subprocess.run(["pdftoppm", "-singlefile", "-r", str(args.dpi), "-png", "-"],
                         input=result.getvalue(), capture_output=True, check=True).stdout
    if not png.startswith(b"\x89PNG"):
        raise ValueError("Could not render the PDF preview.")
    args.out.mkdir(parents=True, exist_ok=False)
    (args.out/"callout.pdf").write_bytes(result.getvalue())
    (args.out/"callout.png").write_bytes(png)
    print(f"Saved {stem} pair at 183 mm. Detail {detail['magnification']:.2f}x. Check leaders and occlusion.")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("scene", type=Path, help="scene.json from biofigure structure --zoom")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--preset", help="when comparing presets, select the panel family")
    p.add_argument("--label", nargs=2, action="append", default=[], metavar=("KEY", "SIDE"),
                   help="e.g. --label A:64 top --label component right")
    p.add_argument("--component-name")
    p.add_argument("--font", type=Path, default=Path("/System/Library/Fonts/Supplemental/Arial.ttf"))
    p.add_argument("--dpi", type=int, default=300)
    try:
        assemble(p.parse_args())
    except ImportError as exc:
        p.exit(2, f"Structure callouts need a Python runtime with ReportLab and pypdf. {exc}\n")
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as exc:
        p.exit(2, f"Structure callout failed: {exc}\n")
