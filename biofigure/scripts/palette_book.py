#!/usr/bin/env python3
"""Build a categorical and continuous palette sampler with matched synthetic data.

Requires matplotlib, reportlab, pypdf, pdftoppm, and an embeddable Chinese TrueType
font. Install colorspacious for simulated nearest-pair warnings.
"""
import argparse
from io import BytesIO
from pathlib import Path
import re
import subprocess
import tempfile

from palette_preview import _composition, _simulated_pairs
from palette_select import LIB, _library
from scientific_palette import gradients

W, H = 210, 297  # A4, all coordinates in mm from the upper left
TICK = 8.5
INK, SUB, TEAL, RISK = '#142936', '#425A68', '#15675E', '#8B442B'
BOOK, COVER, SCALES = 'BioFigure配色手册.pdf', '总览.png', '渐变.png'


def collections(library):
    """Fail before writing if a numbered colorway is missing or ambiguous."""
    entries = [p for p in library['palettes'] if 'style_code' in p]
    entries.sort(key=lambda p: str(p['style_code']))
    if [p['style_code'] for p in entries] != [f'B{i:02}' for i in range(1, 21)]:
        raise ValueError('需要 B01 至 B20 各一套配色')
    groups = {}
    for p in entries:
        colors, keywords = p.get('colors', []), p.get('keywords')
        if (not all(isinstance(p.get(k), str) and p[k].strip()
                    for k in ('collection', 'label', 'brief', 'use'))
                or not isinstance(keywords, list) or not keywords
                or not all(isinstance(k, str) and k.strip() for k in keywords)
                or not isinstance(colors, list) or len(colors) != 6
                or not all(isinstance(c, str) and re.fullmatch('#[0-9a-fA-F]{6}', c) for c in colors)
                or len(set(c.upper() for c in colors)) != 6):
            raise ValueError(f"{p['style_code']} 需要完整的说明、关键词和六个不同的 HEX 值")
        groups.setdefault(p['collection'], []).append(p)
    if len(groups) != 4 or any(len(row) != 5 for row in groups.values()):
        raise ValueError('选样册需要四组，每组五套配色')
    return groups


def warning(colors):
    """Distances are a heuristic for the five shown categories, not certification."""
    pairs = _simulated_pairs(colors[:5], 'ABCDE', '#FFFFFF')
    if not pairs:
        return '本次未做色觉与灰度模拟', RISK
    notes = [label + ' ' + '/'.join(pairs[key][1])
             for key, label in [('cvd', '色觉'), ('gray', '灰度')] if pairs[key][0] < 10]
    return ('易混      ' + '     ·     '.join(notes), RISK) if notes else ('成图后再检查小色块', SUB)


def _fonts():
    from matplotlib import font_manager as fm
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont

    available = {font.name for font in fm.fontManager.ttflist}
    cn = next((f for f in ('Heiti SC', 'Microsoft YaHei', 'SimHei', 'WenQuanYi Zen Hei',
                           'STHeiti') if f in available), None)
    if not cn:
        raise RuntimeError('需要可内嵌的中文 TrueType 字体，如黑体或微软雅黑')
    latin = 'Arial' if 'Arial' in available else 'DejaVu Sans'
    for alias, family, weight in [('CN', cn, 300), ('CNB', cn, 400 if cn == 'Heiti SC' else 700),
                                  ('EN', latin, 'normal'), ('ENB', latin, 'bold')]:
        path = fm.findfont(fm.FontProperties(family=family, weight=weight), fallback_to_default=False)
        face = 1 if family == 'Heiti SC' and path.lower().endswith('.ttc') else 0
        pdfmetrics.registerFont(TTFont(alias, path, subfontIndex=face))
    return latin


def _chart(fig, y, colors, latin):
    """Paint nested cumulative bars back to front to avoid hairline PDF seams."""
    from figure_style import bf_outline

    ax = fig.add_axes([24/W, 1-(y+31)/H, 52/W, 31/H])
    xs = range(5)
    rows = _composition(5)
    for i in reversed(range(5)):
        cumulative = [sum(v) for v in zip(*rows[:i+1])]
        ax.bar(xs, cumulative, width=.69, color=colors[i], edgecolor='none', linewidth=0,
               antialiased=False)
    ax.bar(xs, [100]*5, width=.69, facecolor='none', **bf_outline('bar', colors[:5], edge=INK))
    ax.set_ylim(0, 102)
    ax.set_yticks([0, 25, 50, 75, 100])
    ax.set_xlim(-.56, 4.56)
    ax.set_xticks(xs, [f'S{v+1}' for v in xs])
    ax.spines[['top', 'right']].set_visible(False)
    ax.spines['left'].set_bounds(0, 100)
    for side in ('left', 'bottom'):
        ax.spines[side].set(linewidth=.54, color=INK)
    ax.tick_params(direction='out', colors=INK, length=2.3, width=.54, pad=2.5, labelsize=TICK)
    for tick in ax.get_xticklabels()+ax.get_yticklabels():
        tick.set_fontfamily(latin)
    ax.set_xlabel('Sample', fontsize=9, color=INK, fontfamily=latin, labelpad=2.5)
    ax.set_ylabel('Share (%)', fontsize=9, color=INK, fontfamily=latin, labelpad=2.5)
    return ax


def _pages(groups, path):
    from matplotlib import rc_context
    from matplotlib.figure import Figure
    from pypdf import PdfReader, PdfWriter
    from reportlab.lib.units import mm
    from reportlab.lib.colors import HexColor, linearlyInterpolatedColor
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfgen.canvas import Canvas
    from figure_style import bf_legend_sizes, bf_outline

    latin = _fonts()
    writer = PdfWriter()
    writer.add_metadata({'/Title': 'BioFigure 科研配色手册', '/Author': 'BioFigure'})
    legend = bf_legend_sizes(TICK)['legend_text']

    def text(x, y, s, pt=9, color=INK, *, bold=False, limit=None, right=False, center=False):
        font = ('EN' if s.isascii() else 'CN') + ('B' if bold else '')
        face = pdfmetrics.getFont(font).face
        width = pdfmetrics.stringWidth(s, font, pt)/mm
        if any(ord(ch) not in face.charWidths for ch in s):
            raise ValueError(f'{font} 字体缺少字形：{s}')
        if right:
            x -= width
        elif center:
            x -= width/2
        if (limit is not None and width > limit) or x < 0 or x + width > W:
            raise ValueError(f'文字超出预定栏宽：{s}')
        canvas.setFillColor(color)
        canvas.setFont(font, pt)
        canvas.drawString(x*mm, (H-y)*mm - (.35 if s.isascii() else .36)*pt, s)
        return x+width

    def key(x, y, width, height, color, edge):
        canvas.setFillColor(color)
        canvas.setStrokeColor(edge['edgecolor'])
        canvas.setLineWidth(edge['linewidth'])
        canvas.rect(x*mm, (H-y-height/2)*mm, width*mm, height*mm, fill=1, stroke=1)

    def rule(x, y):
        canvas.setStrokeColor('#B6C5CA')
        canvas.setLineWidth(.4)
        canvas.line(x*mm, (H-y)*mm, 198*mm, (H-y)*mm)

    def overview():
        text(12, 21, '20 套分类配色', 21, bold=True)
        text(12, 30, '名称按顺序列出前三色。每套六色，从左到右对应类别 A 至 F。', 10, SUB)
        for g, (name, entries) in enumerate(groups.items()):
            start = 40 + g*61
            rule(text(12, start, name, 12, TEAL, bold=True, limit=95)+4, start)
            for i, p in enumerate(entries):
                y = start+9+10*i
                text(12, y, p['style_code'], 10.5, SUB, bold=True)
                text(25, y, p['label'], 10.5, bold=True, limit=34)
                edge = bf_outline('legend', p['colors'], edge=INK)
                for j, c in enumerate(p['colors']):
                    key(61 + j*13.5, y, 12.5, 7.2, c, edge)
                text(145, y, p['use'], 9.5, SUB, limit=53)
        text(12, 286, '第 2 至 5 页对照堆叠效果与 HEX 色值。连续数值请看第 6 至 7 页的顺序色阶与发散色阶。', 9, SUB)

    def detail(title, entries, fig):
        text(12, 21, title, 21, bold=True)
        text(12, 30, '各图使用相同的五个模拟样本。A 至 E 自下向上堆叠，第六色 F 供增加类别时使用。', 10, SUB)
        for i, p in enumerate(entries):
            y = 41 + 49*i
            colors = p['colors']
            if i:
                rule(12, y-4.8)
            _chart(fig, y, colors, latin)
            edge = bf_outline('legend', colors[:5], edge=INK)
            for idx in range(6):
                at = y+2+idx*5.7+(2.6 if idx==5 else 0)
                key(79, at, 3, 3, colors[idx], edge)
                text(83.4, at, 'ABCDEF'[idx], legend)
                text(88, at, colors[idx].upper(), legend, SUB, limit=15)
            text(111, y+2, p['style_code'], 13, TEAL, bold=True)
            text(125, y+2, p['label'], 14, bold=True, limit=72)
            text(111, y+12, p['use'], 11, bold=True, limit=87)
            text(111, y+21, p['brief'], 10.5, SUB, limit=87)
            note, color = warning(colors)
            text(111, y+32, note, 9, color, limit=87)
        text(12, 286, '色觉和灰度模拟各提示一对易混色（CAM02-UCS 距离小于 10 时）。可加直接标注，定稿前请按成图尺寸复核。', 8.3, SUB)

    def ramp(x, y, width, height, stops):
        # The vector bar and the matrix use the same equally spaced RGB stops.
        box = (x*mm, (H-y-height/2)*mm, width*mm, height*mm)
        clip = canvas.beginPath()
        clip.rect(*box)
        canvas.saveState()
        canvas.clipPath(clip, stroke=0)
        canvas.linearGradient(x*mm, 0, (x+width)*mm, 0, stops)
        canvas.restoreState()
        canvas.setStrokeColor(INK)
        canvas.setLineWidth(.45)
        canvas.rect(*box, stroke=1, fill=0)

    def scale_name(x, y, scale):
        end = text(x, y, scale['label'], 10.5, bold=True, limit=45)
        if scale.get('scheme'):
            end = text(end+3, y, scale['scheme'], 9, SUB, limit=68-end)
        return end

    def scale_overview(scales):
        text(12, 9, 'BioFigure', 10.5, TEAL, bold=True)
        text(12, 21, '12 套科研渐变', 21, bold=True)
        text(12, 30, '色带从左到右对应低值到高值。下方标注两端和发散中心的 HEX 色值。', 10, SUB)
        for kind, name, hint, y0 in [('sequential','顺序色阶','比较数量或强度',40),
                                     ('diverging','发散色阶','比较参照值两侧的变化',197)]:
            x = text(12, y0, name, 12, TEAL, bold=True)
            rule(text(x+5, y0, hint, 9.5, SUB)+4, y0)
            for i, p in enumerate(s for s in scales if s['kind']==kind):
                y = y0+13+i*18.5
                text(12, y-3, p['code'], 11, TEAL, bold=True)
                scale_name(26, y-3, p)
                text(12, y+4.5, p['use'], 9.5, SUB, limit=57)
                colors = p['stops']
                ramp(74, y-3, 124, 8, [HexColor(c) for c in colors])
                text(74, y+4.5, colors[0], 8.5, SUB)
                text(198, y+4.5, colors[-1], 8.5, SUB, right=True)
                if kind=='diverging':
                    text(136, y+4.5, colors[len(colors)//2], 8.5, SUB, center=True)
        text(12, 286, '手册第 6 至 7 页用同一组模拟数据对照热图与点图。正式作图时按变量的实际范围和单位标注色条。', 9, SUB)

    def scale_page(title, scales):
        text(12, 21, title, 20, bold=True)
        text(12, 30, '顺序色阶表示大小，发散色阶区分参照值两侧的变化。右侧两图使用同一模拟矩阵。', 10, SUB)
        text(12, 40, '色阶与适用变量', 10, SUB, bold=True)
        text(137, 40, '热图', 10, SUB, bold=True, center=True)
        text(180, 40, '点图', 10, SUB, bold=True, center=True)
        # Positions on a shared scale, including both endpoints and the centre.
        matrix = ((0, 1, 2, 0, 5, 6, 8, 9), (2, 1, 3, 2, 7, 9, 8, 10),
                  (5, 4, 5, 6, 4, 3, 6, 7), (4, 6, 7, 5, 2, 4, 3, 5),
                  (9, 7, 8, 9, 3, 0, 2, 1), (8, 10, 8, 6, 1, 2, 1, 3))
        for i, scale in enumerate(scales):
            y = 49 + i*39.5
            rule(12, y-5)
            text(12, y, scale['code'], 12, TEAL, bold=True)
            end = scale_name(25, y, scale)
            text(111, y, scale['use'], 9.5, SUB, right=True, limit=108-end)
            stops = [HexColor(c) for c in scale['stops']]
            if (scale['kind'] not in ('sequential', 'diverging') or len(stops)<2
                    or (scale['kind']=='diverging' and len(stops)%2==0)):
                raise ValueError(f"{scale['code']} 需要有序色标，发散色阶须指定中心色")

            def sample(v):
                pos = v*(len(stops)-1)/10
                j = min(int(pos), len(stops)-2)
                return linearlyInterpolatedColor(stops[j], stops[j+1], j, j+1, pos)

            fills = list(map(sample, range(11)))
            ramp(14, y+8, 95, 6, stops)
            sequential = scale['kind']=='sequential'
            ticks = ('0', '0.25', '0.5', '0.75', '1') if sequential else ('-1', '-0.5', '0', '0.5', '1')
            for j, label in enumerate(ticks):
                x = 14 + j*95/4
                canvas.line(x*mm, (H-y-11)*mm, x*mm, (H-y-12.2)*mm)
                text(x, y+14.8, label, 8.5, center=True)
            text(12, y+21.5, '顺序色阶' if sequential else '发散色阶', 9, TEAL, bold=True)
            text(111, y+21.5, scale['note'], 9, right=True, limit=83)
            text(12, y+29, '低值', 8, SUB)
            text(20, y+29, scale['stops'][0], 8, SUB)
            text(88, y+29, '高值', 8, SUB)
            text(111, y+29, scale['stops'][-1], 8, SUB, right=True)
            if not sequential:
                text(49, y+29, '中心', 8, SUB)
                text(57, y+29, scale['stops'][len(stops)//2], 8, SUB)
            cell_edge = bf_outline('heatmap', scale['stops'])
            dot_edge = bf_outline('point', scale['stops'], edge=INK)
            for r, row in enumerate(matrix):
                cy = y+2.5+4.5*r
                for c, value in enumerate(row):
                    color = fills[value]
                    key(119+4.5*c, cy, 4.5, 4.5, color, cell_edge)
                    canvas.setStrokeColor(dot_edge['edgecolor'])
                    canvas.setLineWidth(dot_edge['linewidth'])
                    canvas.circle((164.25+4.5*c)*mm, (H-cy)*mm, 1.78*mm, fill=1, stroke=1)
        text(12, 286, '示例采用归一化数值。正式作图按数据范围标注色条，跨面板比较同一变量时统一范围和方向。', 9, SUB)

    scales = gradients()
    if ([p['code'] for p in scales] != [f'G{n:02}' for n in range(1, 13)] or
            sum(p['kind']=='sequential' for p in scales) != 8):
        raise ValueError('需要 G01 至 G12 共八条顺序色阶与四条发散色阶')
    pages = [('20 套分类配色', None), *groups.items(),
             ('连续色阶   G01 至 G06', None), ('连续色阶   G07 至 G12', None)]
    for page, (title, entries) in enumerate(pages, 1):
        buffer = BytesIO()
        canvas = Canvas(buffer, pagesize=(W*mm, H*mm), invariant=1)
        text(12, 9, 'BioFigure', 10.5, TEAL, bold=True)
        text(198, 9, f'{page:02}   /   {len(pages):02}', 9, SUB, right=True)
        if page == 1:
            overview()
        elif entries is None:
            offset = (page-len(groups)-2)*6
            scale_page(title, scales[offset:offset+6])
        else:
            fig = Figure(figsize=(W/25.4, H/25.4))
            detail(title, entries, fig)
        canvas.save()
        sheet = writer.add_page(PdfReader(buffer).pages[0])
        if entries:
            chart = BytesIO()
            with rc_context({'pdf.fonttype': 42, 'savefig.bbox': None}):
                fig.savefig(chart, format='pdf', transparent=True)
            sheet.merge_page(PdfReader(chart).pages[0])
        sheet.compress_content_streams()
        writer.add_outline_item(title=title, page_number=page-1)
    writer.write(path)
    # The standalone overview fits all twelve bars on one sheet.
    overview_path = path.with_name('scales.pdf')
    canvas = Canvas(str(overview_path), pagesize=(W*mm, H*mm), invariant=1)
    scale_overview(scales)
    canvas.save()
    return overview_path


def build(output_dir):
    groups = collections(_library(LIB.read_bytes()))
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    # Rasterize the quick references only after the main book is complete.
    with tempfile.TemporaryDirectory(dir=output_dir) as tmp:
        directory = Path(tmp)
        overview = _pages(groups, directory/BOOK)
        for source, name in [(directory/BOOK, COVER), (overview, SCALES)]:
            subprocess.run(['pdftoppm', '-singlefile', '-r', '254', '-png',
                            str(source), str((directory/name).with_suffix(''))], check=True)
        for name in (BOOK, COVER, SCALES):
            (directory/name).replace(output_dir/name)
    return output_dir/BOOK, output_dir/COVER


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', required=True, type=Path)
    destination = parser.parse_args().output_dir
    for file in build(destination):
        print(file)
    print(destination/SCALES)
