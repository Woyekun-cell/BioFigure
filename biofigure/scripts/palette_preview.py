"""Palette proofs with identical synthetic observations. These are not final figures."""
from pathlib import Path
import math


def _composition(n):
    """Return the original five compositions as percentages, in label order."""
    rows = [[1 + .65 * math.cos((j + .55) * (v + 1)) for v in range(5)] for j in range(n)]
    totals = list(map(sum, zip(*rows)))
    return [[100 * a / b for a, b in zip(row, totals)] for row in rows]


def _simulated_pairs(colors, labels, background):
    """Check each displayed candidate, including alternatives missing detailed diagnostics."""
    if len(colors) < 2:
        return {}
    try:
        from palette_check import evaluate
        report = evaluate(colors, background=background)
    except ImportError:
        return {}
    views = report['views']
    result = {}
    for key, names in [('cvd', ('deutan_100', 'protan_100', 'tritan_100')), ('gray', ('grayscale',))]:
        pair = min((views[name]['closest_pair'] for name in names), key=lambda x: x['distance'])
        result[key] = (pair['distance'], [labels[i] for i in pair['indices_zero_based']])
    return result


def _proof(decision):
    from matplotlib import font_manager as fonts
    from matplotlib.figure import Figure
    from matplotlib.backends.backend_agg import FigureCanvasAgg
    from matplotlib.patches import Rectangle
    from matplotlib.lines import Line2D
    from figure_style import bf_outline, bf_legend_sizes
    from palette_select import _attributes, _stops, _library, LIB

    choices = [decision, *decision.get('alternatives', [])]
    categorical = decision['kind'] == 'categorical'
    levels = decision.get('levels', [])
    n = len(levels)
    if n > 16:
        raise ValueError('超过 16 类请先拆分面板再做配色预览')
    mark, bg, alpha = decision['mark'], decision['background'], decision['alpha']
    dark = _attributes('#FFFFFF', bg, 1)[1] > 4
    ink, muted, alert = (('#F4F6F9', '#C6D0DC', '#FFD8A6') if dark else
                         ('#1A2937', '#495866', '#904025'))
    installed = {font.name for font in fonts.fontManager.ttflist}
    latin = 'Arial' if 'Arial' in installed else 'DejaVu Sans'
    cn = next((name for name in ('Noto Sans CJK SC', 'PingFang SC', 'Microsoft YaHei',
                                'Hiragino Sans GB', 'SimHei') if name in installed), None)

    def label(zh, en):
        return zh if cn else en

    # Physical dimensions in mm, typography in points. Keep the plotting area identical
    # for each palette, with one legend column and one diagnostics column below it.
    tick = 8.5
    legend = bf_legend_sizes(tick)['legend_text']
    margin, gap, slot = 4, 7.5, 72
    plot_top, plot_height = 11.5, 42
    row_pitch = 5.4
    legend_top = plot_top + plot_height + 15.5
    width = margin * 2 + slot * len(choices) + gap * (len(choices)-1)
    height = legend_top + (max(5, n)-1) * row_pitch + 5 if categorical else 33
    fig = Figure(figsize=(width/25.4, height/25.4), dpi=254, facecolor=bg)
    FigureCanvasAgg(fig)
    labels = []

    def text(x, y, value, size=legend, shade=ink, *, align='left', cap=None, family=None, weight='normal'):
        if not value.isascii():
            family = cn or latin
        artist = fig.text(x/width, 1-y/height, value, fontsize=size, color=shade, ha=align, va='center',
                          family=family or latin, weight=weight, parse_math=False)
        if cap and artist.get_window_extent().width * 25.4 / fig.dpi > cap:
            raise ValueError(f'图例或色标文字过长，请使用无歧义短名：{value}')
        labels.append(artist)

    def rectangle(x, y, w, h, color, edge):
        fig.add_artist(Rectangle((x/width, 1-(y+h)/height), w/width, h/height, facecolor=color,
                                 transform=fig.transFigure, **edge))

    def proof_legend(x, entry, shown, edge):
        # Key and label are adjacent. HEX values share a left-aligned column.
        names = []
        for j, (k, fill) in enumerate(zip(levels, shown)):
            y = legend_top + row_pitch*j
            if mark in ('line', 'point'):
                fig.add_artist(Line2D([(x+.1)/width, (x+2.9)/width], [1-y/height]*2, color=fill,
                    lw=1.05 if mark == 'line' else 0, transform=fig.transFigure))
                fig.add_artist(Line2D([(x+1.5)/width], [1-y/height], marker='o', ms=4.5,
                    markerfacecolor=fill, markeredgecolor=edge['edgecolor'],
                    markeredgewidth=edge['linewidth'], transform=fig.transFigure))
            else:
                rectangle(x, y-1.5, 3, 3, fill, edge)
            text(x+4.4, y, k, cap=18)
            names.append(labels[-1].get_window_extent().width * 25.4 / fig.dpi)
        codes_at = x + 4.4 + max(names) + 3.4
        for j, k in enumerate(levels):
            text(codes_at, legend_top + row_pitch*j, entry['mapping'][k], shade=muted,
                 family='DejaVu Sans Mono', cap=13)

        right = x + slot
        block = x + 40
        text(block, legend_top, label('最低背景对比度', 'Min. contrast'), shade=muted)
        text(right, legend_top, f"{entry['contrast_min']:.2f} : 1", align='right')
        if n == 1:
            return
        pairs = _simulated_pairs(shown, levels, bg)
        if not pairs:
            text(block, legend_top + row_pitch, label('未进行色觉模拟', 'CVD not simulated'), shade=muted)
            return
        distance, pair = pairs['cvd']
        text(block, legend_top+row_pitch, label('色觉模拟最小色差', 'Min. CVD distance'), shade=muted)
        text(right, legend_top+row_pitch, f'{distance:.2f}', align='right', shade=alert if distance < 10 else ink)
        risks = [(key,name) for key,name in [('cvd', label('色觉模拟', 'CVD')), ('gray', label('灰度', 'Grayscale'))]
                 if pairs[key][0] < 10]
        for j, (key, name) in enumerate(risks):
            value, pair = pairs[key]
            short = [k.split()[-1] for k in pair]
            if any(sum(k.split()[-1] == suffix for k in levels) != 1 for suffix in short):
                short = pair
            risk = label(f'{name}近似色', f'{name} pair')
            y = legend_top + (3+j)*row_pitch
            text(block, y, risk, shade=alert)
            pair_text = ' / '.join(short)
            if len(pair_text) > 9:
                pair_text = ' / '.join(str(levels.index(k)+1) for k in pair)
                pair_text = label('第 ', 'Rows ') + pair_text + label(' 项', '')
            text(right, y, pair_text, shade=alert, align='right', cap=16)

    for i, entry in enumerate(choices):
        x = margin + (gap + slot)*i
        key = entry['palette_id']
        title = key.removeprefix('biofigure-').replace('-inspired', '').replace('-', ' ').title()
        for abbr in ('Npg', 'Aaas', 'Nejm', 'Jama'):
            title = title.replace(abbr, abbr.upper())
        if entry.get('style_code'):
            title = entry['style_code']+label(' '+('按标签调整' if entry.get('adapted') else entry['style_name']),'')
        elif entry.get('scale_code'):
            name = entry['scale_name']
            if entry.get('direction')==-1:
                name = '反向 '+name
            title = entry['scale_code']+label(' '+name,'')
        text(x+slot/2, 5, title, 9.5, align='center', cap=slot, weight='bold')
        if not categorical:
            if 'stops' in entry:
                stops = entry['stops']
            else:
                palette = next(p for p in _library(LIB.read_bytes())['palettes'] if p['id'] == key)
                stops = _stops(palette)[::entry['direction']]
            lo, hi = decision['limits']
            mid = decision['center']
            middle = (mid-lo)/(hi-lo) if mid is not None else .5
            # Center the neutral stop on the actual reference value, even for asymmetric limits.
            def scale(t):
                return slot*(t*2*middle if t <= .5 else middle+(t*2-1)*(1-middle))
            for j, clr in enumerate(stops):
                a, b = (scale(max(0, min(1, k/(len(stops)-1)))) for k in (j-.5, j+.5))
                rectangle(x+a, 10, b-a, 9, _attributes(clr, bg, alpha)[3], dict(edgecolor='none', antialiased=False))
            if decision.get('explicit',{}).get('stack_outline')!='none':
                rectangle(x,10,slot,9,'none',dict(edgecolor=ink,linewidth=.48))
            text(x, 22.5, f'{lo:g}', tick)
            text(x+slot, 22.5, f'{hi:g}', tick, align='right')
            if mid is not None:
                at = x + middle*slot
                rectangle(at-.06, 19, .12, 1.5, ink, dict(edgecolor='none'))
                near_edge = min(middle, 1-middle) < .22
                text(at, 27.5 if near_edge else 22.5, f'{mid:g}', tick,
                     align=('left' if middle < .5 else 'right') if near_edge else 'center')
            kind = label('顺序色阶','Sequential') if mid is None else label('发散色阶','Diverging')
            usage = label(' · '+entry['use'],'') if entry.get('use') else ''
            text(x+slot if middle < .22 else x, 28, kind+usage,
                 shade=muted, align='right' if middle < .22 else 'left')
            continue

        ax = fig.add_axes([(x+13)/width, 1-(plot_top+plot_height)/height, (slot-13)/width, plot_height/height],
                          facecolor=bg)
        xs = list(range(5))
        # Pre-composite exactly as in the diagnostic. This also keeps transparent
        # neighboring segments from creating a darker stripe at a shared pixel.
        shown = [_attributes(entry['mapping'][k], bg, alpha)[3] for k in levels]
        outline = decision.get('explicit', decision).get('stack_outline', 'outer') != 'none'
        edge = bf_outline('point' if mark in ('line','point') else 'bar', shown, bg)
        if mark in ('point', 'line'):
            for j, fill in enumerate(shown):
                ys = [j+.32*math.sin((v+j)*1.7) for v in xs]
                ax.plot(xs, ys, marker='o', ms=4.5, lw=1.05, linestyle='-' if mark=='line' else 'none',
                        color=fill, markeredgecolor=edge['edgecolor'], markeredgewidth=edge['linewidth'])
            ax.set_ylim(-.75, n-.25)
            ax.set_yticks(range(0, n, max(1, math.ceil(n/5))))
            y_label = label('模拟值', 'Simulated value')
        else:
            totals = [0.]*5
            for fill, portions in zip(shown, _composition(n)):
                ax.bar(xs, portions, width=.69, bottom=totals, edgecolor='none', color=fill,
                       linewidth=0, antialiased=False)
                totals = [a+b for a,b in zip(totals, portions)]
            if outline:
                ax.bar(xs, totals, width=.69, facecolor='none', **edge)
            else:
                edge = {'edgecolor':'none', 'linewidth':0}
            ax.set_ylim(0, 102)
            ax.set_yticks([0, 25, 50, 75, 100])
            ax.spines['left'].set_bounds(0, 100)
            y_label = label('占比 (%)', 'Share (%)')
        ax.set_xlim(-.56, 4.56)
        ax.set_xticks(xs, [f'S{v+1}' for v in xs])
        ax.spines[['top','right']].set_visible(False)
        for side in ('left', 'bottom'):
            ax.spines[side].set(linewidth=.54, color=ink)
        ax.tick_params(direction='out', colors=ink, length=2.3, width=.54, pad=2.5, labelsize=tick)
        for t in ax.get_xticklabels()+ax.get_yticklabels():
            t.set_fontfamily(latin)
            labels.append(t)
        labels.append(ax.set_xlabel(label('模拟样本', 'Simulated sample'), fontsize=9, color=ink,
                                    fontfamily=cn or latin, labelpad=3))
        labels.append(ax.set_ylabel(y_label, fontsize=9, color=ink, fontfamily=cn or latin, labelpad=3))
        legend_edge = edge if mark in ('line','point') or not outline else bf_outline('legend', shown, bg, edge['edgecolor'])
        proof_legend(x, entry, shown, legend_edge)

    fig.canvas.draw()
    extents = [t.get_window_extent() for t in labels]
    for i, box in enumerate(extents):
        if not fig.bbox.contains(*box.min) or not fig.bbox.contains(*box.max):
            raise ValueError('预览标签超出画布：' + labels[i].get_text())
        if any(box.overlaps(other) for other in extents[:i]):
            raise ValueError('预览标签重叠：' + labels[i].get_text())
    return fig


def render(decision, output):
    output = Path(output)
    fmt = output.suffix.lower().lstrip('.')
    if fmt not in ('png', 'pdf'):
        raise ValueError('配色预览需要 PNG 或 PDF 路径')
    if output.exists():
        raise FileExistsError(output)
    fig = _proof(decision)
    with output.open('xb') as stream:
        fig.savefig(stream, format=fmt, facecolor=decision['background'])
