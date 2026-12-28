#!/usr/bin/env python3
"""Advisory sRGB palette diagnostics. Dependencies: numpy, colorspacious.

Machado et al. CVD emulation via colorspacious; CAM02-UCS distances use
the library's default viewing conditions. This does not certify a figure.
Sources: https://colorspacious.readthedocs.io/en/latest/tutorial.html
https://colorspace.r-forge.r-project.org/articles/color_vision_deficiency.html
"""
import argparse
import json
import re
from numbers import Real


KINDS = ("categorical", "sequential", "diverging")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--colors", nargs="+", required=True, help="Opaque #RRGGBB colors in display order")
    parser.add_argument("--kind", choices=KINDS, default="categorical")
    parser.add_argument("--background", default="#FFFFFF")
    parser.add_argument("--warning-distance", type=float, default=10,
                        help="Heuristic CAM02-UCS warning distance, NOT an accessibility standard")
    args = parser.parse_args()
    try:
        report = evaluate(args.colors, args.kind, args.background, args.warning_distance)
    except ValueError as exc:
        parser.error(str(exc))
    except ImportError as exc:
        parser.error(f"missing optional diagnostic dependency: {exc}; use an existing environment with numpy/colorspacious, or R colorspace")
    print(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False))


def evaluate(colors, kind="categorical", background="#FFFFFF", warning_distance=10, *, pairwise=False):
    """Return diagnostics without printing. Pair indices refer to the zero-based input order."""
    if kind not in KINDS:
        raise ValueError(f"unsupported palette kind: {kind!r}")
    if isinstance(colors, (str, bytes)) or not hasattr(colors, "__iter__"):
        raise ValueError("expected an ordered sequence of #RRGGBB colors")
    colors = list(colors)
    if not 2 <= len(colors) <= 256:
        raise ValueError("provide between 2 and 256 colors")
    if kind == "diverging" and len(colors) < 3:
        raise ValueError("diverging palettes require at least 3 colors including the intended center")
    if isinstance(warning_distance, bool) or not isinstance(warning_distance, Real) or not 0 < warning_distance < 1000:
        raise ValueError("warning-distance must be finite and positive, below 1000")
    for c in [*colors, background]:
        if not isinstance(c, str) or not re.fullmatch(r"#[0-9a-fA-F]{6}", c):
            raise ValueError(f"expected opaque #RRGGBB, got {c!r}")

    import numpy as np
    from colorspacious import cspace_convert

    def rgb(c):
        return np.array([int(c[i:i+2], 16) / 255 for i in (1, 3, 5)])

    def linear(x):
        return np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)

    def luminance(x):
        return linear(x) @ np.array([.2126, .7152, .0722])

    values = np.array([rgb(c) for c in colors])
    y = luminance(values)
    bg = float(luminance(rgb(background)))
    contrast = (np.maximum(y, bg) + .05) / (np.minimum(y, bg) + .05)
    report = {
        "kind": kind, "input_colors": colors, "background": background,
        "certifies_accessibility": False,
        "distance_metric": "CAM02-UCS Euclidean; default colorspacious viewing conditions",
        "warning_distance_heuristic": warning_distance,
        "contrast_to_background": contrast.tolist(), "views": {}, "warnings": [],
        "limits": ["Opaque palette only; inspect actual marks, text, alpha, labels and background separately.",
                   "CVD simulation is approximate; clipping can affect simulated colors and distances.",
                   "Distance threshold is a screening heuristic, not a publication or WCAG requirement.",
                   "Gradients need manual review of ordered progression, data limits and neutral value."]
    }
    gray = np.where(y <= .0031308, 12.92 * y, 1.055 * y ** (1 / 2.4) - .055)
    view_inputs = {"normal": values, "grayscale": np.repeat(gray[:, None], 3, axis=1)}
    for name, cvd, severity in [("deutan_50", "deuteranomaly", 50),
                                ("deutan_100", "deuteranomaly", 100),
                                ("protan_50", "protanomaly", 50),
                                ("protan_100", "protanomaly", 100),
                                ("tritan_100", "tritanomaly", 100)]:
        view_inputs[name] = cspace_convert(values,
            {"name": "sRGB1+CVD", "cvd_type": cvd, "severity": severity}, "sRGB1")
    for name, raw in view_inputs.items():
        clipped = np.clip(raw, 0, 1)
        near = None
        if kind == "categorical":
            ucs = cspace_convert(clipped, "sRGB1", "CAM02-UCS")
            distances = np.linalg.norm(ucs[:, None, :] - ucs[None, :, :], axis=2)
            if pairwise and name.endswith("_100"):
                # Copy before excluding the diagonal so the matrix stays JSON-safe.
                report.setdefault("cvd_pair_distances", {})[name] = distances.tolist()
            np.fill_diagonal(distances, np.inf)
            i, j = np.unravel_index(np.argmin(distances), distances.shape)
            near = {"indices_zero_based": [int(i), int(j)], "distance": float(distances[i, j])}
            if near["distance"] < warning_distance:
                report["warnings"].append(f"{name}: colors {i+1}/{j+1} may be hard to distinguish; inspect and add non-color cues")
        report["views"][name] = {
            "colors": ["#" + "".join(f"{int(v):02X}" for v in np.rint(c * 255)) for c in clipped],
            "clipped_colors": int(np.count_nonzero(np.any((raw < -1e-7) | (raw > 1+1e-7), axis=1))),
            "relative_luminance": luminance(clipped).tolist(), "closest_pair": near
        }
    return report


if __name__ == "__main__":
    main()
