"""Render an existing local protein as a PyMOL source panel, without opening a GUI."""
from __future__ import annotations

import argparse
import csv
import hashlib
from io import BytesIO
import json
import math
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PROTEIN = "polymer.protein"
# Independent display settings. Source distinctions and applicability: references/protein-structure.md
COMMON = dict(ray_opaque_background=1, ray_shadow=0, antialias=2, specular=0,
              ray_trace_mode=1, ray_trace_disco_factor=1)
PRESETS = {
    "macaron": dict(depth_cue=0, cartoon_flat_sheets=1, cartoon_tube_radius=0.8,
                    cartoon_oval_length=1.5, cartoon_oval_width=0.2, cartoon_loop_radius=0.2,
                    ray_trace_gain=0.005, ray_trace_depth_factor=1, ambient=1.0,
                    direct=0.0, reflect=0.0, specular_intensity=0, spec_reflect=0, shininess=0),
    "paper": dict(valence=0, ray_trace_gain=0.1, ray_trace_color="black",
                  ambient=0.4, direct=0.45, reflect=1, reflect_power=0, cartoon_sampling=10,
                  cartoon_flat_sheets=0, cartoon_gap_cutoff=0, cartoon_side_chain_helper=1,
                  ribbon_width=8, line_width=2.5, sphere_scale=0.25),
    "lab": dict(valence=0, ray_trace_gain=0.1, ray_trace_color="gray30", power=0.2, ambient=0.4),
}
# BioFigure adaptation of the public paper settings and the printed appearance.
# Keep the original three-way comparison stable for existing scenes.
STYLES = {**PRESETS, "baker": dict(PRESETS["paper"], ray_trace_color="gray42",
                                   depth_cue=0, cartoon_side_chain_helper=0,
                                   ambient=0.53, reflect=0.45, reflect_power=1)}
# Preserve the screenshot's decimal RGB anchors without 8-bit quantization.
MACARON = [(0.69, 0.64, 0.82), (0.60, 0.78, 0.88), (0.65, 0.82, 0.71),
           (0.87, 0.86, 0.55), (0.98, 0.87, 0.55), (0.97, 0.69, 0.49), (0.96, 0.64, 0.49)]
GRADIENTS = {
    "paper": "FFEFD5 FFE2D8 FFD5DB EAC9D8 C6C7E2 ABBDE2 99A5D4",
    "lab": "FFE0AC FFC6B2 FFACB7 D59AB5 9596C6 6686C5 4B5FAA",
}
IPD = ["#4B2E83", "#4196B5", "#B41F85"]
NUCLEIC = "polymer.nucleic"
SOFT = dict(ray_trace_mode=0, ray_shadow=0, depth_cue=0, ambient=0.43,
            direct=0.55, reflect=0.35, specular=0.16, specular_intensity=0.16,
            spec_reflect=0.16, shininess=24, cartoon_smooth_loops=1, cartoon_fancy_helices=1)


def library_colors(name, kind):
    import yaml
    if name == "ipd" and kind == "categorical":
        return IPD
    book = yaml.safe_load((ROOT / "palettes/palette-library.yaml").read_text(encoding="utf-8"))
    entry = next((p for p in book["palettes"] if p["id"] == name), None)
    if not entry or entry["kind"] != kind:
        raise ValueError(f"Use a {kind} BioFigure palette for this encoding. Got {name!r}.")
    colors = entry["colors"]
    if lut := entry.get("lookup_table"):
        path = (ROOT / lut["path"]).resolve()
        if (not path.is_relative_to((ROOT / "palettes").resolve())
                or hashlib.sha256(path.read_bytes()).hexdigest() != lut["sha256"]):
            raise ValueError(f"Palette table failed verification for {name}.")
        with path.open(encoding="utf-8", newline="") as stream:
            colors = [r["hex"] for r in csv.DictReader(stream) if r["palette_id"] == name]
        if len(colors) != lut["rows"]:
            raise ValueError(f"Incomplete color scale for {name}.")
    if not all(re.fullmatch(r"#[0-9A-Fa-f]{6}", x) for x in colors):
        raise ValueError("Palette must contain opaque RGB colors.")
    return colors


def chain_palette(chains, mode, overrides, palette=None):
    if overrides:
        if mode == "gradient" or palette:
            raise ValueError("Use explicit chain colors without --palette or --colors gradient.")
        colors = {}
        for item in overrides:
            key, _, value = item.partition("=")
            if key in colors or not re.fullmatch(r"#[0-9A-Fa-f]{6}", value):
                raise ValueError("Each chain needs one CHAIN=#RRGGBB mapping.")
            colors[key] = value.upper()
        if set(colors) != set(chains):
            raise ValueError(f"Map every protein chain exactly once. Found {chains!r}.")
    elif mode == "gradient" or (mode == "auto" and len(chains) == 1):
        return {}
    else:
        values = library_colors(palette or default_palette(chains), "categorical")
        if len(chains) > len(values):
            raise ValueError("Too few chain colors. Choose a larger palette or group with --chain-color.")
        colors = dict(zip(chains, values))
    # Only simple identifiers can enter the replayable PML selectors.
    if any(not re.fullmatch(r"[A-Za-z0-9_]*", key) for key in colors):
        raise ValueError("Unsupported chain identifier for PML. Use a gradient for an overview.")
    return colors


def default_palette(chains):
    if len(chains) <= len(IPD):
        return "ipd"
    return "biofigure-contrast-8" if len(chains) <= 8 else "npg-inspired-10"


def gradient(name):
    if name == "baker":
        name = "lab"
    if name == "macaron":
        return MACARON
    codes = (GRADIENTS[name].split() if name in GRADIENTS
             else [c[1:] for c in library_colors(name, "sequential")])
    return [tuple(v / 255 for v in bytes.fromhex(h)) for h in codes]


def style_lines(name, colors, palette):
    settings = {**COMMON, **STYLES[name]}
    lines = ["hide everything", f"show cartoon, {PROTEIN}", "bg_color white"]
    lines += [f"set {key}, {value}" for key, value in settings.items()]
    if colors:
        lines += [f'color 0x{value[1:]}, {PROTEIN} and chain "{key}"' for key, value in colors.items()]
    else:
        rgb = gradient(palette)
        keys = [f"bf{i:03}" for i in range(1, len(rgb) + 1)]
        lines += [f"set_color {key}, {list(triplet)}" for key, triplet in zip(keys, rgb)]
        lines.append(f"spectrum count, {' '.join(keys)}, {PROTEIN}, byres=0")
    return lines


def residue_selector(key):
    chain, _, resi = key.partition(":")
    if not re.fullmatch(r"[A-Za-z0-9_]*", chain) or not re.fullmatch(r"-?[0-9]+[A-Za-z]?", resi):
        raise ValueError(f"Use CHAIN:RESI, e.g. A:64, including any insertion code. Got {key!r}.")
    number = resi.replace("-", r"\-")
    return f'chain "{chain}" and resi {number}'


def layer_lines(cmd, args):
    """Resolve optional layers from the loaded structure. No raw selections from the CLI."""
    rep = args.representation
    if args.component == "" or (not args.component and (args.component_style or args.component_at is not None
                                                        or args.accent is not None or rep == "component")):
        raise ValueError("Supply --component RESN for a component style, accent or isolated view.")
    if args.component and not re.fullmatch(r"[A-Za-z0-9]{1,5}", args.component):
        raise ValueError("Use one alphanumeric residue name for --component.")
    if args.accent is not None and not re.fullmatch(r"#[0-9a-fA-F]{6}", args.accent):
        raise ValueError("Use #RRGGBB for --accent.")
    if rep == "component" and (args.nucleic or args.focus or args.zoom):
        raise ValueError("Use a protein overview for --focus, --nucleic or --zoom.")
    if not 0 <= args.fade < 1 or (args.fade and rep not in ("cartoon", "cylinders")):
        raise ValueError("Use --fade in [0, 1) with cartoon or cylinders. A second transparent layer can erase the cartoon.")
    if args.focus_color is not None and (not args.focus or not re.fullmatch(r"#[0-9a-fA-F]{6}", args.focus_color)):
        raise ValueError("Supply --focus and a #RRGGBB focus color.")
    if args.zoom and not (args.focus or args.component):
        raise ValueError("Use --zoom with explicit --focus residues or a --component.")
    if rep == "surface" and (args.component or args.focus):
        print("Review visibility: the opaque surface can obscure the feature. Consider --representation shell.", file=sys.stderr)

    settings = {} if not args.lighting else SOFT.copy()
    if args.lighting == "relief":
        settings.update(ambient_occlusion_mode=1, ambient_occlusion_scale=12, ambient_occlusion_smooth=6)
    lines, shown = [], {}
    if rep in ("component", "surface"):
        lines.append(f"hide cartoon, {PROTEIN}")
    else:
        shown[PROTEIN] = ["cartoon"]
    if rep == "cylinders":
        settings.update(cartoon_cylindrical_helices=1, cartoon_helix_radius=1.85, cartoon_loop_radius=0.2)
    if args.fade:
        lines.append(f"set cartoon_transparency, {args.fade}, {PROTEIN}")
    if rep in ("surface", "shell"):
        shown.setdefault(PROTEIN, []).append("surface")
        settings.update(surface_quality=1, surface_mode=0)
        if rep == "shell":
            settings.update(surface_color="gray80", transparency=0.83)
        lines.append(f"show surface, {PROTEIN}")

    info = dict(protein=rep, cartoon_fade=args.fade, lighting=args.lighting or "preset")
    if args.nucleic:
        chains = sorted(cmd.get_chains(NUCLEIC))
        if not chains or any(not re.fullmatch(r"[A-Za-z0-9_]*", c) for c in chains):
            raise ValueError("Expected nucleic acids with simple chain IDs for --nucleic.")
        palette = ["#294666", "#5796BD"] if len(chains) == 2 else ["#294666"] * len(chains)
        mapping = dict(zip(chains, palette))
        info["nucleic"] = dict(style=args.nucleic, colors=mapping, atoms=cmd.count_atoms(NUCLEIC))
        settings.update(cartoon_nucleic_acid_mode=4, cartoon_ladder_radius=0.25,
                        cartoon_ladder_mode=int(args.nucleic != "backbone"), cartoon_ring_finder=1,
                        cartoon_ring_mode=2 if args.nucleic == "bases" else 0)
        lines.append(f"show cartoon, {NUCLEIC}")
        lines.extend(f'color 0x{v[1:]}, {NUCLEIC} and chain "{k}"' for k, v in mapping.items())
        shown[NUCLEIC] = ["cartoon"]

    if args.component:
        at = f" and {residue_selector(args.component_at)}" if args.component_at is not None else ""
        selection = f'(resn "{args.component}" and not polymer and not solvent{at})'
        atoms = cmd.count_atoms(selection)
        if not atoms:
            raise ValueError("No matching non-polymer, non-solvent component. Check the residue name.")
        bonded = bool(cmd.get_bonds(selection))
        kind = args.component_style or ("sticks" if bonded else "spheres")
        if not bonded and kind == "sticks":
            raise ValueError("This component has no displayable internal bonds. Use --component-style spheres.")
        accent = (args.accent or ("#F19DA8" if args.preset == "baker" else "#EE882C")).upper()
        sites = set()
        cmd.iterate(selection, "sites.add((chain, resi))", space={"sites": sites})
        if args.zoom and len(sites) != 1:
            raise ValueError("Several components match. Choose one with --component-at CHAIN:RESI for --zoom.")
        info["component"] = dict(resn=args.component, style=kind, accent=accent, atoms=atoms,
                                 sites=sorted(f"{c}:{r}" for c, r in sites), selection=selection)
        settings.update(valence=0)
        if kind == "balls":
            settings.update(stick_radius=0.14, sphere_scale=0.25)
        elif kind == "sticks":
            settings.update(stick_radius=0.30)
        else:
            settings.update(sphere_scale=1.0)
        shown[selection] = ["sticks", "spheres"] if kind == "balls" else [kind]
        lines.extend(f"show {r}, {selection}" for r in shown[selection])
        lines.append(f"color 0x{accent[1:]}, {selection}")
        for element, color in (("O", "E35545"), ("N", "3A62BC"), ("FE", "904648"), ("S", "E3B32A")):
            lines.append(f"color 0x{color}, {selection} and elem {element}")
    if args.focus:
        info["focus"] = {}
        info["focus_color"] = (args.focus_color or "#48B5AD").upper()
        for key in dict.fromkeys(args.focus):
            sel = f"({PROTEIN} and {residue_selector(key)} and not hydro)"
            ids = set()
            cmd.iterate(sel, "ids.add((segi, chain, resi, resn))", space={"ids": ids})
            if len(ids) != 1:
                raise ValueError(f"Expected one protein residue for {key!r}. Check chain and residue ID.")
            _, chain, resi, resn = ids.pop()
            if not cmd.get_bonds(sel):
                raise ValueError(f"No sticks can be drawn for {key}. Check the input atoms.")
            # Keep the ribbon's original color when recoloring the atoms of a focus residue.
            ca = []
            cmd.iterate(sel + " and name CA", "ca.append(color)", space={"ca": ca})
            if not ca:
                raise ValueError(f"Missing alpha carbon in {key}. Check the input atoms.")
            original = cmd.get_color_tuple(ca[0])
            ribbon = bytes(round(x*255) for x in original).hex()
            info["focus"][key] = dict(resn=resn, chain=chain, resi=resi, selection=sel, atoms=cmd.count_atoms(sel),
                                      ribbon_color="#" + ribbon.upper())
            shown[sel] = ["sticks"]
            lines += [f"set cartoon_color, 0x{ribbon}, {sel}", f"show sticks, {sel}",
                      f"set stick_radius, 0.19, {sel}", f"color 0x{info['focus_color'][1:]}, {sel}"]
            for elem, color in (("O", "E35545"), ("N", "3A62BC"), ("S", "E3B32A")):
                lines.append(f"color 0x{color}, {sel} and elem {elem}")
    return [f"set {k}, {v}" for k, v in settings.items()] + lines, settings, shown, info


def verify_layers(cmd, shown):
    for rep in ("cartoon", "surface", "sticks", "spheres"):
        expected = " or ".join(key for key, roles in shown.items() if rep in roles) or "none"
        if cmd.count_atoms(f"({expected}) and not rep {rep}") or cmd.count_atoms(f"rep {rep} and not ({expected})"):
            raise ValueError(f"PyMOL {rep} selection differs from the requested layers.")


def read_view(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    view = data.get("view") if isinstance(data, dict) else data
    validate_view(view)
    return view, data if isinstance(data, dict) else {}


def validate_view(view):
    if (not isinstance(view, list) or len(view) != 18 or
            not all(type(x) in (float, int) and math.isfinite(x) for x in view) or
            view[11] >= 0 or view[15] >= view[16] or not 0 < abs(view[17]) < 180):
        raise ValueError("Expected a BioFigure scene.json or an 18-number PyMOL get_view array.")
    for i in range(0, 9, 3):
        for j in range(0, i + 1, 3):
            if abs(sum(view[i+k] * view[j+k] for k in range(3)) - (i == j)) > 0.001:
                raise ValueError("Expected an orthonormal PyMOL camera rotation.")


def check_colors(cmd, colors):
    observed = set()
    cmd.iterate(PROTEIN, "pairs.add((chain, color))", space={"pairs": observed})
    if colors:
        actual = {(key, "#" + bytes(round(x * 255) for x in cmd.get_color_tuple(index)).hex().upper())
                  for key, index in observed}
        if actual != set(colors.items()):
            raise ValueError("Rendered atom colors do not match the requested chain mapping.")
    elif len({index for _, index in observed}) < 2:
        raise ValueError("PyMOL did not apply an order gradient.")


def ray(cmd, size, dpi):
    from PIL import Image, ImageChops
    raw = cmd.png(None, width=size[0], height=size[1], dpi=dpi, ray=1, quiet=1)
    with Image.open(BytesIO(raw)) as im:
        if im.size != size:
            raise ValueError("PyMOL returned a different size than requested.")
        # Ray fog and antialiasing can leave fractional alpha even on an opaque background.
        rgb = Image.new("RGB", size, "white")
        rgb.paste(im, mask=im.getchannel("A") if "A" in im.getbands() else None)
    box = ImageChops.difference(rgb, Image.new("RGB", size, "white")).getbbox()
    if not box:
        raise ValueError("Empty scene. Check the structure and camera.")
    return rgb, box


def frame(cmd, size, angles, shown):
    """Centre actual projected ink using a small orthographic proof before final rendering."""
    cmd.set("orthoscopic", 1)
    target = " or ".join(shown)
    cmd.orient("polymer" if NUCLEIC in shown else PROTEIN)
    for axis, angle in zip("xyz", angles):
        cmd.turn(axis, angle)
    cmd.zoom(target, buffer=3, complete=1)
    preview = tuple(round(n * 480 / max(size)) for n in size)
    w, h = preview
    _, (l, t, r, b) = ray(cmd, preview, 72)
    v = list(cmd.get_view())
    scale = -2 * v[11] * math.tan(math.radians(abs(v[17])) / 2) / h
    v[9] += (w - l - r) * scale / 2
    v[10] += (t + b - h) * scale / 2
    v[11] *= max((r - l) / w, (b - t) / h) / 0.88
    cmd.set_view(v)
    cmd.clip("atoms", 5, target)
    return list(cmd.get_view())


def pdf_panel(rgb, mm):
    """Embed one lossless RGB image at the intended physical size, without JPEG conversion."""
    from pypdf import PdfReader, PdfWriter
    from pypdf.generic import DecodedStreamObject, DictionaryObject, NameObject as N, NumberObject as I
    writer = PdfWriter()
    w, h = (v * 72 / 25.4 for v in mm)
    page = writer.add_blank_page(w, h)
    image = DecodedStreamObject()
    image.set_data(rgb.tobytes())
    obj = image.flate_encode()
    obj.update({N("/Type"): N("/XObject"), N("/Subtype"): N("/Image"), N("/Width"): I(rgb.width),
                N("/Height"): I(rgb.height), N("/ColorSpace"): N("/DeviceRGB"), N("/BitsPerComponent"): I(8)})
    page[N("/Resources")] = DictionaryObject({N("/XObject"): DictionaryObject({N("/Im"): writer._add_object(obj)})})
    stream = DecodedStreamObject()
    stream.set_data(f"q {w:.7f} 0 0 {h:.7f} 0 0 cm /Im Do Q".encode("ascii"))
    page[N("/Contents")] = writer._add_object(stream)
    buf = BytesIO()
    writer.write(buf)
    pages = PdfReader(buf).pages
    if len(pages) != 1 or pages[0]["/Resources"]["/XObject"]["/Im"].get_data() != rgb.tobytes():
        raise ValueError("PDF image does not match the ray-traced pixels.")
    return buf.getvalue()


def project(points, view, size):
    """Orthographic camera coordinates in output pixels, origin at the top left."""
    import numpy as np
    v = np.asarray(view)
    xy = (points - v[12:15]) @ v[:9].reshape((3, 3))[:, :2] + v[9:11]
    scale = -2 * v[11] * math.tan(math.radians(v[17] / 2)) / size[1]
    return xy * [1 / scale, -1 / scale] + np.asarray(size) / 2


def detail_camera(cmd, view, info, size, saved):
    """Reframe only. Keep the same orientation, model, colors and surrounding cartoon."""
    import numpy as np
    if view[17] <= 0:
        raise ValueError("Use an orthographic overview for --zoom.")
    keys = {k: v["selection"] for k, v in info.get("focus", {}).items()}
    if "component" in info:
        keys["component"] = info["component"]["selection"]
    points = {key: cmd.get_coords(sel) for key, sel in keys.items()}
    if saved is None:
        xy = project(np.concatenate(list(points.values())), view, size)
        scale = -2 * view[11] * math.tan(math.radians(view[17] / 2)) / size[1]
        center = (xy.max(0) + xy.min(0)) / 2
        magnification = min(np.asarray(size) / (np.ptp(xy, axis=0) + 5.0 / scale))
        detail = view.copy()
        detail[9] -= (center[0] - size[0]/2) * scale
        detail[10] += (center[1] - size[1]/2) * scale
        detail[11] /= magnification
        cmd.set_view(list(map(float, detail)))
        cmd.clip("atoms", 5, "all")
        detail = list(cmd.get_view())
    else:
        validate_view(saved)
        detail = saved
        cmd.set_view(saved)
    if any(abs(detail[i]-view[i]) > 1e-5 for i in (*range(9), 12, 13, 14, 17)):
        raise ValueError("Detail orientation or origin does not match the overview.")
    mag = view[11] / detail[11]
    if mag <= 1:
        raise ValueError("The feature already fills the frame. Narrow the selection or use a wider overview.")
    scale = -2 * view[11] * math.tan(math.radians(view[17] / 2)) / size[1]
    mid = np.array(size)/2 + (np.asarray(view[9:11])-detail[9:11]) * [1 / scale, -1 / scale]
    delta = np.array(size)/(2*mag)
    marks = {}
    for key, coords in points.items():
        xy = project(coords, detail, size)
        if (xy.min(0) < 2).any() or (xy.max(0) > np.asarray(size)-2).any():
            raise ValueError(f"{key} falls outside the matched detail. Recheck the shared coordinate frame.")
        ends = {side: xy[(xy[:,axis]*sign).argmax()].tolist()
                for side, axis, sign in (("top",1,-1),("bottom",1,1),("left",0,-1),("right",0,1))}
        marks[key] = dict(center_px=xy.mean(0).tolist(), bounds_px=[*xy.min(0).tolist(), *xy.max(0).tolist()],
                          ends_px=ends)
    return dict(view=detail, magnification=mag, marks=marks,
                overview_rect_px=[*(mid-delta).tolist(), *(mid+delta).tolist()])


def save_panel(files, name, rgb, lines, view, args):
    w, h = rgb.size
    commands = ["# Apply in a fresh PyMOL session after loading the same single structure.",
                f"viewport {w}, {h}", *lines, "set_view (" + ", ".join(map(str, view)) + ")",
                f"# png {name}.png, width={w}, height={h}, dpi={args.dpi}, ray=1"]
    files[name + ".pml"] = ("\n".join(commands) + "\n").encode()
    png = BytesIO()
    rgb.save(png, "PNG", dpi=(args.dpi, args.dpi))
    files[name + ".png"] = png.getvalue()
    files[name + ".pdf"] = pdf_panel(rgb, args.size_mm)


def render_one(name, args, data, fmt, size, view, saved_detail):
    import pymol2
    from pymol import CmdException
    files = {}
    with pymol2.PyMOL() as pm:
        cmd = pm.cmd
        cmd.feedback("disable", "all", "actions")
        try:
            cmd.load_raw(data, fmt, "bf_input", multiplex=0)
        except CmdException as exc:
            raise ValueError("PyMOL could not read these coordinates.") from exc
        count = cmd.count_atoms(PROTEIN)
        if not count or cmd.count_states("all") != 1 or cmd.get_names("objects") != ["bf_input"]:
            raise ValueError("Supply one protein structure with a single state. No model is selected silently.")
        chains = sorted(cmd.get_chains(PROTEIN))
        colors = chain_palette(chains, args.colors, args.chain_color, args.palette)
        neutral = (args.preset == "baker" and (args.focus or args.component) and not args.palette
                   and not args.chain_color and args.colors == "auto" and len(chains) == 1)
        if neutral:
            colors = {chains[0]: "#D0D0D0"}
            if not re.fullmatch(r"[A-Za-z0-9_]*", chains[0]):
                raise ValueError("Use a simple chain ID for the neutral context.")
        palette = ("neutral" if neutral else "custom" if args.chain_color else
                   args.palette or (default_palette(chains) if colors else name))
        coords = cmd.get_coords("all").tobytes()
        secondary = []
        cmd.iterate(PROTEIN + " and name CA", "rows.append((chain, resi, ss or 'L'))", space={"rows": secondary})
        ss_hash = hashlib.sha256(json.dumps(secondary).encode()).hexdigest()
        details = dict(pymol=cmd.get_version()[0], protein_atoms=count, chains=chains,
                       secondary_structure_sha256=ss_hash,
                       coloring=colors or "atom-order gradient (spectrum count)",
                       coordinates_sha256=hashlib.sha256(coords).hexdigest())
        cmd.viewport(*size)
        lines = style_lines(name, colors, palette)
        cmd.do("\n".join(lines), log=0, echo=0)
        cmd.sync()
        check_colors(cmd, colors)
        layers, settings, shown, info = layer_lines(cmd, args)
        details.update(layers=info, hidden_protein_atoms=0 if PROTEIN in shown else count,
                       hidden_nonprotein_atoms=cmd.count_atoms(f"not polymer.protein and not ({' or '.join(shown)})"))
        if layers:
            lines.extend(layers)
            cmd.do("\n".join(layers), log=0, echo=0)
            cmd.sync()
        verify_layers(cmd, shown)
        if view is None:
            view = frame(cmd, size, args.rotate, shown)
        cmd.set_view(view)
        rgb, box = ray(cmd, size, args.dpi)
        if min(box[0], box[1], size[0]-box[2], size[1]-box[3]) < 2:
            raise ValueError("Rendering touches the page edge. Review camera and aspect ratio.")
        if cmd.get_coords("all").tobytes() != coords or max(abs(x-y) for x,y in zip(cmd.get_view(), view)) > 1e-4:
            raise ValueError("Coordinates or camera changed during rendering.")
        style = dict(palette=palette, ink_bbox_px=box, settings={
            key: cmd.get(key) for key in {**COMMON, **STYLES[name], **settings}})
        if args.focus:
            style["ribbon_colors"] = {k: r.pop("ribbon_color") for k,r in info["focus"].items()}
        save_panel(files, name, rgb, lines, view, args)
        if args.zoom:
            detail = detail_camera(cmd, view, info, size, saved_detail)
            extra = []
            if args.representation in ("cartoon", "cylinders"):
                detail["cartoon_fade"] = args.detail_fade if args.detail_fade is not None else max(0.43, args.fade)
                extra = [f"set cartoon_transparency, {detail['cartoon_fade']}, {PROTEIN}"]
                cmd.do(extra[0], log=0, echo=0)
                cmd.sync()
            local, _ = ray(cmd, size, args.dpi)
            if cmd.get_coords("all").tobytes() != coords or max(abs(a-b) for a,b in zip(cmd.get_view(),detail["view"])) > 1e-4:
                raise ValueError("Coordinates or camera changed during the close-up.")
            save_panel(files, name + "-detail", local, lines + extra, detail["view"], args)
            details["detail"] = detail
    return view, details, style, files


def run(args):
    if args.out.exists() or args.out.is_symlink():
        raise ValueError("Output already exists. Choose a new --out directory.")
    fmt = {".pdb": "pdb", ".cif": "cif", ".mmcif": "cif"}.get(args.input.suffix.lower())
    if not fmt or not args.input.is_file():
        raise ValueError("Supply an existing local .pdb, .cif or .mmcif coordinate file.")
    view, prior = read_view(args.view) if args.view else (None, {})
    if args.preset is None:
        primary = prior.get("primary_preset", "macaron" if "macaron" in (prior.get("presets") or {}) else None)
        args.preset = primary if isinstance(primary, str) and primary in STYLES else "baker"
    if args.fade is None:
        accent_scene = args.preset == "baker" and (args.focus or args.component) and args.representation in ("cartoon", "cylinders")
        args.fade = 0.20 if accent_scene else 0.0
    if args.detail_fade is not None and (not args.zoom or args.representation not in ("cartoon", "cylinders")
                                         or not 0 <= args.detail_fade < 1):
        raise ValueError("Use --detail-fade in [0, 1) with --zoom and cartoon or cylinders.")
    args.size_mm = args.size_mm or prior.get("size_mm", [89, 89])
    if args.dpi is None:
        args.dpi = prior.get("dpi", 600)
    if (not isinstance(args.size_mm, list) or len(args.size_mm) != 2
            or not all(type(x) in (int, float) and math.isfinite(x) for x in [*args.size_mm, *args.rotate])
            or type(args.dpi) is not int or args.dpi < 1):
        raise ValueError("Use finite dimensions, rotations and a positive DPI.")
    size = tuple(round(n * args.dpi / 25.4) for n in args.size_mm)
    if min(size) < 128 or max(size) > 4096 or max(size) > 4 * min(size):
        raise ValueError("Use 128–4096 pixels per side and aspect ratio up to 4:1. Adjust --size-mm or --dpi.")
    if args.zoom and prior.get("detail") and "size_mm" in prior and prior["size_mm"] != args.size_mm:
        raise ValueError("Keep the original --size-mm to compare two matched zoom panels.")
    data = args.input.read_bytes()
    if not data:
        raise ValueError("Empty coordinate file.")
    import PIL
    import pypdf
    scene = dict(input=args.input.name, input_sha256=hashlib.sha256(data).hexdigest(),
                 renderer_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                 size_mm=args.size_mm, pixels=size, dpi=args.dpi,
                 representation="isolated component" if args.representation == "component" else "protein " + args.representation,
                 camera_source="saved view" if args.view else "orient + rotate + fit",
                 rotation_deg=None if args.view else args.rotate, presets={},
                 visual_review="required", pdf="lossless raster", pillow=PIL.__version__, pypdf=pypdf.__version__)
    files = {}
    names = list(PRESETS) if args.preset == "compare" else [args.preset]
    scene["primary_preset"] = names[0]
    for i, name in enumerate(names):
        prior_detail = (prior if i == 0 else scene).get("detail", {})
        if not isinstance(prior_detail, dict):
            raise ValueError("Invalid saved detail camera.")
        job = (name, args, data, fmt, size, view, prior_detail.get("view"))
        if i == 0:
            view, details, style, panel = render_one(*job)
            scene.update(details, view=view)
            ss_hash = details["secondary_structure_sha256"]
            if prior.get("secondary_structure_sha256", ss_hash) != ss_hash:
                print("Review secondary structure: chain IDs, residues or helix/sheet assignments differ from the saved scene.", file=sys.stderr)
        else:
            # A second PyMOL session in the same process can change ray-traced edge pixels.
            from concurrent.futures import ProcessPoolExecutor
            from multiprocessing import get_context
            with ProcessPoolExecutor(1, mp_context=get_context("spawn")) as worker:
                camera, other, style, panel = worker.submit(render_one, *job).result()
            if camera != view or other != details:
                raise ValueError("The comparison requires identical coordinates, chain roles and camera.")
        scene["presets"][name] = style
        files.update(panel)
    scene["sha256"] = {f: hashlib.sha256(raw).hexdigest() for f, raw in files.items()}
    files["scene.json"] = (json.dumps(scene, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    args.out.mkdir(parents=True, exist_ok=False)
    for filename, raw in files.items():
        with (args.out / filename).open("xb") as out:
            out.write(raw)
    print(f"Saved {', '.join(names)} in {args.out} ({size[0]} x {size[1]} px). "
          f"{scene['protein_atoms']} protein atoms, {scene['hidden_nonprotein_atoms']} non-protein atoms hidden. "
          "Review PNG and PDF at final size.")


def main():
    p = argparse.ArgumentParser(prog="biofigure structure", description=__doc__,
        epilog="Optional dependencies: Python with pymol2, Pillow, pypdf and PyYAML. No network access.")
    p.add_argument("input", type=Path, help="single-state PDB or mmCIF file")
    p.add_argument("--out", type=Path, required=True, help="new output directory for PNG, PDF, PML and scene.json")
    p.add_argument("--preset", choices=[*STYLES, "compare"],
                   help="baker (default, adapted paper look), macaron, paper, lab, or compare the three legacy styles")
    p.add_argument("--colors", choices=["auto", "gradient", "chain"], default="auto",
                   help="auto uses an order gradient for one chain and distinct colors for multiple chains")
    p.add_argument("--palette", help="independent of lighting: macaron, paper, lab or sequential ID for gradients, ipd or categorical ID for chains")
    p.add_argument("--chain-color", action="append", default=[], metavar="CHAIN=#RRGGBB",
                   help="repeat once per protein chain to use manuscript colors")
    layers = p.add_argument_group("optional display layers")
    layers.add_argument("--representation", default="cartoon",
                        choices=["cartoon", "cylinders", "shell", "surface", "component"],
                        help="protein cartoon, helix cylinders, translucent shell, opaque surface or isolated component")
    layers.add_argument("--lighting", choices=["soft", "relief"], help="override preset lighting with smooth shading or ambient occlusion")
    layers.add_argument("--fade", type=float, help="cartoon transparency in [0, 1), default 0.20 with baker focus/component")
    layers.add_argument("--component", metavar="RESN", help="show all matching non-polymer, non-solvent residues, e.g. HEM")
    layers.add_argument("--component-at", metavar="CHAIN:RESI", help="choose one occurrence, e.g. A:155")
    layers.add_argument("--component-style", choices=["sticks", "balls", "spheres"], help="sticks, ball-and-stick or spheres (auto for isolated ions)")
    layers.add_argument("--accent", help="component color #RRGGBB, with O, N, Fe and S colored by element")
    layers.add_argument("--nucleic", choices=["backbone", "ladder", "bases"], help="include nucleic acid chains")
    layers.add_argument("--focus", action="append", default=[], metavar="CHAIN:RESI",
                        help="show an explicitly identified protein residue as sticks, repeat for more")
    layers.add_argument("--focus-color", help="focus carbon color #RRGGBB, with O, N and S colored by element")
    layers.add_argument("--zoom", action="store_true",
                        help="also render a matched close-up of the supplied residues and/or one component")
    layers.add_argument("--detail-fade", type=float, help="cartoon transparency in the close-up, default at least 0.43")
    camera = p.add_mutually_exclusive_group()
    camera.add_argument("--rotate", type=float, nargs=3, default=[0, 0, 0], metavar=("X", "Y", "Z"),
                        help="camera turns in degrees after orient, followed by framing")
    camera.add_argument("--view", type=Path, help="reuse the camera from scene.json or a JSON array of 18 PyMOL values")
    p.add_argument("--size-mm", nargs=2, type=float, metavar=("W", "H"), help="default 89 x 89 mm, or the saved scene size")
    p.add_argument("--dpi", type=int, help="default 600, or the saved scene DPI")
    try:
        run(p.parse_args())
    except ImportError as exc:
        p.exit(2, f"Structure rendering needs a Python environment with PyMOL (pymol2), Pillow and pypdf. {exc}\n")
    except (OSError, ValueError, OverflowError) as exc:
        p.exit(2, f"Structure rendering failed: {exc}\n")


if __name__ == "__main__":
    main()
