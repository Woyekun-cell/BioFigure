"""Read-only color consultation unless the caller requests a proof or decision file."""
from copy import copy
from scientific_palette import gradients, numeric_kind, scale_by_id, scale_guide, scale_mentions, strip_scales
import json
from pathlib import Path
import re

import palette_select as palette


def add_parser(cmds):
    parser = cmds.add_parser("colors", help="Describe colors, compare swatches, or revisit a previous suggestion")
    parser.add_argument("--list", action="store_true", help="Show B01–B20 categorical palettes and G01–G12 continuous scales")
    parser.add_argument("--request", default="")
    parser.add_argument("--family")
    parser.add_argument("--no-preferences", action="store_true")
    parser.add_argument("--task")
    parser.add_argument("--preview", type=Path, metavar="PNG")
    parser.add_argument("--output", type=Path, help="Save the decision as a new JSON file")
    parser.add_argument("--previous", type=Path, help="Previous decision or colors --json output")
    parser.add_argument("--json", action="store_true")
    palette.add_arguments(parser)
    # Distinguish an explicit 1 from an omitted alpha on a follow-up request.
    parser.set_defaults(alpha=None)
    return parser


def _name(item):
    if item.get("style_code"):
        if item.get("adapted"):
            return item["style_code"] + "（按标签调整）"
        return item["style_code"] + " " + item["style_name"]
    if item.get("scale_code"):
        return item["scale_code"] + " " + item["scale_name"] + ("（反向）" if item["direction"]==-1 else "")
    if item.get("endpoints"):
        def hue(c):
            light,_,h,_ = palette._attributes(c,"#FFFFFF",1.)
            return ("浅" if light[0]>.8 else "深" if light[0]<.48 else "") + palette.HUES[h]
        return "到".join(map(hue,item["endpoints"])) + "（" + item["palette_id"] + "）"
    return "自定配色" if item["palette_id"] == "custom" else item["palette_id"]


def reply(decision):
    """Explain only the actual mapping returned by the palette resolver."""
    notes = []
    if decision.get("simulated_levels"):
        notes.append("先用 A–E 五个模拟类别试色。")
    alternatives = decision.get("alternatives", [])
    first = ("按你给的顺序，第一套是" if decision.get("comparison") else
             "选用" if decision.get("filters", {}).get("palette") else "建议用")
    name = _name(decision)
    if decision["kind"] == "categorical":
        colors = list(decision["mapping"].values())
        reason = f"共 {len(colors)} 类"
        if decision.get("use"):
            reason += "，适合" + decision["use"]
        if decision.get("locked"):
            reason += f"，已按标签锁定 {len(decision['locked'])} 色"
        notes.append(f"{first} {name}。{reason}。")
        notes.append("  ".join(f"{key} {value}" for key,value in decision["mapping"].items()))
    else:
        lo, hi = decision["limits"]
        low, high = decision["endpoints"]
        center = decision.get("center")
        midpoint = f"，以 {center:g} 为中心" if center is not None else ""
        notes.append(f"{first} {name}。从 {lo:g} 的 {low} 到 {hi:g} 的 {high}{midpoint}。")
    if alternatives:
        options = [f"第{i}套 {_name(item)}" + (f"（{item['alternative_reason']}）" if item.get("alternative_reason") else "")
                   for i, item in enumerate(alternatives, 2)]
        notes.append("还可以比较" + "、".join(options) + "。")
    if decision.get("warnings"):
        notes.append("。".join(decision["warnings"]) + "。")
    if alternatives and alternatives[0].get("style_code"):
        notes.append(f"想用第二套，可以说「用 {alternatives[0]['style_code']}」。带上上一轮结果也可以说「换一批」。")
    elif alternatives:
        notes.append("带上上一轮结果，可以说「选第二套」或「换一批」。")
    return "\n".join(notes)


def _scale_text(scales):
    lines = ["连续色阶按数值从低到高排列。"]
    for g in scales:
        kind = "顺序" if g["kind"]=="sequential" else "发散"
        detail = f"{g['scheme']}，{kind}" if g.get('scheme') else kind
        lines.append(f"{g['code']} {g['label']}（{detail}）  {g['use']}。{g['note']}")
    return "\n".join(lines)


def _catalog(library):
    keys = ("style_code", "label", "collection", "keywords", "use", "brief", "colors")
    styles = [{k: row[k] for k in keys} for row in library["palettes"] if row.get("style_code")]
    lines = ["分类色板 B01–B20，每套 6 色。名称依次列出前三色，后面标明适用图型或用途。"]
    group = None
    for row in styles:
        if row["collection"] != group:
            group = row["collection"]
            lines.append("\n" + group)
        lines.append(f"{row['style_code']} {row['label']}  {row['use']}")
    lines.extend(["",_scale_text(gradients())])
    return dict(agent="BioFigure", styles=styles, gradients=gradients(), reply="\n".join(lines), advisory_only=True)


def _previous(path):
    if not path:
        return {}
    data = json.loads(path.read_bytes())
    if isinstance(data, dict):
        data = data.get("palette_decision", data)
    if not isinstance(data, dict) or data.get("kind") not in palette.KINDS:
        raise ValueError("请提供上一轮配色的 JSON 决策")
    for key in ("alternatives", "seen", "replayed_labels"):
        if not isinstance(data.get(key, []), list):
            raise ValueError("上一轮的候选列表无效")
    choices = [data, *data.get("alternatives", [])]
    if any(not isinstance(x, dict) or not isinstance(x.get("palette_id"), str) for x in choices):
        raise ValueError("上一轮缺少可复选的色板")
    if not all(isinstance(k, str) for k in data.get("seen", [])):
        raise ValueError("上一轮的色板 ID 无效")
    if data["kind"] == "categorical" and (
            not isinstance(data.get("levels"), list) or not isinstance(data.get("locked", {}), dict)):
        raise ValueError("上一轮缺少分类标签或有效的锁色记录")
    return data


_ORDINAL = re.compile(r"(?:上(?:一)?(?:轮|次|批)|刚才|之前)?的?第\s*([一二三四五六七八九十]|\d{1,2})\s*(?:套|款|个|种)")


def _resume(args, old, library):
    """Resolve a position against that exact comparison, never a fresh ranking."""
    if not old:
        if re.search(r"上(?:一)?(?:轮|次|批)|换一批|再来一批", args.request):
            raise ValueError("复选或换一批需要 --previous 上一轮决策.json")
        args.request = re.sub(r"第([一二三四五六七八九十])套",
                              lambda m: f"第{'一二三四五六七八九十'.index(m[1])+1}套", args.request)
        return []
    choices = [old, *old.get("alternatives", [])]
    selected = []
    # Carry explicit constraints through a simple next-page request, without storing
    # the original prompt or treating a generated choice as a user preference.
    if re.fullmatch(r"\s*(?:再|给我|再给我)?(?:换|来)(?:一批|几套|三套|3套)[。！!\s]*",args.request):
        options = old.get("filters", {})
        explicit = old.get("explicit", {})
        if not isinstance(options,dict) or not isinstance(explicit,dict):
            raise ValueError("上轮配色要求无效")
        phrases = []
        for key, wordings in (
                ("palette_tone", {"muted":"低饱和","deep":"深色系","light":"浅淡","vivid":"明快","balanced":"适中"}),
                ("hue_range", {"warm":"暖色","cool":"冷色","multi":"多色相"}),
                ("stack_outline", {"outer":"只描外缘","none":"无描边"})):
            if explicit.get(key) in wordings:
                phrases.append(wordings[explicit[key]])
        if "cvd_pair_screen" in options:
            phrases.append("检查色觉")
        for name, zh in palette.HUES.items():
            if name in options.get("avoid",[]):
                phrases.append("禁用"+zh+"色")
        for p in library["palettes"]:
            if p["id"] in options.get("exclude",[]):
                phrases.append("不要"+p["id"])
        for k,h in old.get("requested_hues",{}).items():
            if k in args.levels and h in palette.HUES:
                phrases.append(k+"用"+palette.HUES[h]+"色")
        if old["kind"]!="categorical" and args.direction is None:
            args.direction=old.get("direction")
        if phrases:
            args.request += "，"+"，".join(phrases)
    def reference(match):
        value = match[1]
        index = int(value) if value.isdigit() else "一二三四五六七八九十".index(value) + 1
        if not 1 <= index <= len(choices):
            raise ValueError(f"上一轮只有 {len(choices)} 套")
        row = choices[index - 1]
        if not re.search(palette.NEG + "$", args.request[:match.start()], re.I):
            selected.append(row)
        return row.get("style_code") or row["palette_id"]
    args.request = _ORDINAL.sub(reference, args.request)
    if old.get("color_by") and args.color_by != old["color_by"]:
        raise ValueError("颜色变量已变化，请直接指定色板编号")
    # Selecting a position restores its exact mapping once. On the next
    # "换一批" only explicit semantic locks should constrain the new choices.
    inherited = {k: v for k, v in old.get("locked", {}).items()
                 if k not in old.get("replayed_labels", [])}
    pinned = set(inherited)
    if len(selected) == 1:
        chosen = selected[0]
        args.resume_selection = True
        if chosen["palette_id"] == "custom":
            args.request = args.request.replace("custom", "")
        if old["kind"] == "categorical" and not chosen["palette_id"].startswith("cpnet-"):
            inherited = chosen.get("mapping")
            if not isinstance(inherited, dict) or not inherited:
                raise ValueError("上一轮缺少标签与色值")
        elif args.direction is None:
            args.direction = chosen.get("direction")
    if old["kind"] == "categorical":
        changed = {lock.rsplit("=", 1)[0] for lock in args.lock}
        if len(selected) == 1:
            _, _, _, fixed, hues = palette._brief(args.request, library, args.levels)
            changed.update(fixed)
            changed.update(hues)
            args.replayed_labels = [k for k in inherited if k in args.levels and k not in pinned | changed]
        args.lock += [f"{k}={v}" for k, v in inherited.items() if k not in changed and k in args.levels]
    return list(dict.fromkeys([*old.get("seen", []), *(c["palette_id"] for c in choices)]))


def _choose(args, library, preferences, seen):
    # Preserve offsets where a HEX lock precedes the palette names.
    clean = re.sub(palette.HEX, "       ", args.request)
    if args.kind == "categorical":
        mentions = list(palette.studio_mentions(clean, library))
    else:
        mentions = [("bf-"+g["code"].lower(),neg,span) for g,neg,span in scale_mentions(clean)]
    keys = list(dict.fromkeys(k for k, negative, _ in mentions if not negative))
    if len(keys) > 3:
        raise ValueError("一次最多比较三套，请分批选择")
    if not (keys or args.palette_id or args.candidate or getattr(args, "resume_selection", False)):
        args.skip = seen
    if len(keys) < 2:
        return palette.from_args(args, preferences)
    if args.palette_id or args.candidate:
        raise ValueError("比较多套时请只在 --request 指定编号，不重复锁定单款")
    for _, negative, (i, j) in reversed(mentions):
        if not negative:
            args.request = args.request[:i] + " "*(j-i) + args.request[j:]
    results = []
    for key in keys:
        option = copy(args)
        option.palette_id = key
        results.append(palette.from_args(option, preferences))
    decision = results[0]
    decision["comparison"] = True
    decision["alternatives"] = [
        {k: v for k, v in item.items() if k not in ("alternatives", "CAM02_UCS", "stops")}
        for item in results[1:]]
    decision["warnings"] = list(dict.fromkeys(note for item in results for note in item["warnings"]))
    decision["feasible_palettes"] = len(results)
    return decision


def consult(args):
    import personal_style
    from drawing_agent import family_name
    args = copy(args)
    args.lock = list(args.lock)
    library = palette._library(palette.LIB.read_bytes())
    if args.list:
        if args.output or args.preview or args.previous:
            raise ValueError("--list 只列样册，请另行选色或保存决策")
        return _catalog(library)
    if args.preview and args.preview.suffix.lower() != ".png":
        raise ValueError("配色预览请使用 PNG 路径")
    if args.output and args.preview and args.output.resolve() == args.preview.resolve():
        raise ValueError("预览和决策文件需使用不同路径")
    for path in (args.preview, args.output):
        if path and (path.exists() or not path.parent.is_dir()):
            raise ValueError(f"请在现有目录内指定新的文件名，未写入 {path}")

    old = _previous(args.previous)
    scales = scale_guide(args.request)
    if args.palette_id:
        named = scale_by_id(args.palette_id)
        scales = [named] if named else []
    categorical = args.levels or args.kind=="categorical" or any(
        not neg for _,neg,_ in palette.studio_mentions(args.request,library))
    if categorical and scales and any(not neg for _,neg,_ in palette.studio_mentions(args.request,library)):
        args.request = strip_scales(args.request)
    if not old and not categorical and not args.candidate:
        if scales and not args.limits:
            if args.preview or args.output:
                raise ValueError("要生成实际渐变，请给出 --limits 数值范围，发散色阶另需 --center")
            return dict(agent="BioFigure",gradients=scales,reply=_scale_text(scales)+
                        "\n实际绘图时按数据定范围。发散色阶需确认参照值。",
                        advisory_only=True,render_authorized=False,accepted_artifact=False)
        if args.limits and not args.kind:
            args.kind = numeric_kind(args.request,args.center,args.palette_id)
    args.kind = args.kind or old.get("kind", "categorical")
    if old and old["kind"] != args.kind:
        raise ValueError("更换色标类型时请从新一轮开始，不带 --previous")
    simulated = False
    if args.kind == "categorical" and not args.levels:
        args.levels = old.get("levels") or list("ABCDE")
        simulated = old.get("simulated_levels", not old.get("levels"))
    args.mark = args.mark or old.get("mark") or ("stack" if args.kind == "categorical" else "heatmap")
    args.family = family_name(args.family or old.get("family") or
                              {"stack": "composition", "heatmap": "matrix"}.get(args.mark, "other"))
    if args.alpha is None:
        args.alpha = old.get("alpha", 1)
    for key in ("color_by", "limits", "center"):
        if getattr(args, key) is None:
            setattr(args, key, old.get(key))
    if not args.background and not re.search(r"背景|暗底|黑底|深底|dark", args.request, re.I):
        args.background = old.get("background")
    seen = _resume(args, old, library)
    args.studio = True
    preferences = {} if args.no_preferences else personal_style.snapshot(args.family)["defaults"]
    decision = _choose(args, library, preferences, seen)
    seen.extend(item["palette_id"] for item in [decision, *decision["alternatives"]])
    decision.update(family=args.family, simulated_levels=simulated, seen=list(dict.fromkeys(seen)))
    if getattr(args, "replayed_labels", None):
        decision["replayed_labels"] = args.replayed_labels
    result = dict(agent="BioFigure", advisory_only=True, render_authorized=False, accepted_artifact=False,
                  family=args.family, palette_decision=decision, reply=reply(decision))
    if scales and args.kind=="categorical" and not list(scale_mentions(args.request)):
        result["gradients"] = scales
        result["reply"] += "\n如需单独编码连续量，可搭配以下色阶。\n" + _scale_text(scales)
    if args.preview:
        from palette_preview import render
        from color_history import remember
        render(decision, args.preview)
        ids = remember(args.family, args.task, decision, args.preview, comparison=True)
        decision["candidate_ids"] = ids
        result.update(preview=str(args.preview), candidate_ids=ids)
    if args.output:
        text = json.dumps(decision, ensure_ascii=False, indent=2, allow_nan=False)
        with args.output.open("x", encoding="utf-8") as stream:
            stream.write(text + "\n")
        result["output"] = str(args.output)
    return result
