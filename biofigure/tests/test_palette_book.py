"""Check rendered categorical and continuous references against the numbered library."""
from importlib.util import find_spec
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/'scripts'))
import palette_book as book


def entries():
    return [p for p in book._library(book.LIB.read_bytes())['palettes'] if 'style_code' in p]


class PaletteBookTests(unittest.TestCase):
    def test_numbered_collections_are_complete_and_stable(self):
        rows = list(reversed(entries())) + [{'label': 'unnumbered'}]
        groups = book.collections({'palettes': rows})
        self.assertEqual([len(g) for g in groups.values()], [5]*4)
        self.assertEqual([p['style_code'] for g in groups.values() for p in g],
                         [f'B{i:02}' for i in range(1, 21)])

    def test_reject_missing_ambiguous_or_unusable_entries(self):
        rows = entries()
        for change in [{'style_code': rows[1]['style_code']}, {'style_code': None},
                       {'collection': 'extra'}, {'colors': ['#124215']*6},
                       {'colors': None}, {'colors': rows[0]['colors'][:5]},
                       {'keywords': []}, {'brief': ''}]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                book.collections({'palettes': [{**rows[0], **change}] + rows[1:]})
        with self.assertRaises(ValueError):
            book.collections({'palettes': rows[:-1]})

    def test_warning_uses_only_visible_five_and_preserves_missing_checks(self):
        colors = entries()[0]['colors']
        with patch.object(book, '_simulated_pairs', return_value={}) as simulate:
            self.assertIn('未做', book.warning(colors)[0])
            simulate.assert_called_once_with(colors[:5], 'ABCDE', '#FFFFFF')
        for near, far in [('cvd', 'gray'), ('gray', 'cvd')]:
            with patch.object(book, '_simulated_pairs', return_value={
                    near: (9.999, ['C', 'E']), far: (10, ['A', 'B'])}):
                note, _ = book.warning(colors)
                self.assertIn('C/E', note)
                self.assertNotIn('A/B', note)
                self.assertIn('色觉' if near == 'cvd' else '灰度', note)

    def test_number_and_color_name_reproduce_the_printed_five_colors(self):
        from palette_select import choose
        for p in entries():
            for request in [f"用 {p['style_code']} 画堆叠柱图", p['label']]:
                with self.subTest(request=request):
                    result = choose(kind='categorical', levels=list('ABCDE'), mark='stack', request=request)
                    self.assertEqual(result['style_code'], p['style_code'])
                    self.assertEqual(result['mapping'], dict(zip('ABCDE', p['colors'][:5])))

    @unittest.skipUnless(find_spec('matplotlib'), 'Matplotlib required for charts')
    def test_stacks_have_exact_cumulative_heights_and_only_one_frame(self):
        from figure_style import bf_outline
        from matplotlib.figure import Figure
        from matplotlib.colors import to_rgba
        colors = entries()[0]['colors']
        ax = book._chart(Figure(), 41, colors, 'DejaVu Sans')
        self.assertEqual(len(ax.patches), 30)
        for idx in range(5):
            for x, bar in enumerate(ax.patches[(4-idx)*5:(5-idx)*5]):
                self.assertAlmostEqual(bar.get_height(), sum(row[x] for row in book._composition(5)[:idx+1]))
                self.assertEqual(bar.get_linewidth(), 0)
                self.assertEqual(bar.get_facecolor(), to_rgba(colors[idx]))
        edge = bf_outline('bar', colors[:5], edge=book.INK)
        for frame in ax.patches[-5:]:
            self.assertEqual(frame.get_height(), 100)
            self.assertLess(frame.get_width(), 1)
            self.assertEqual(frame.get_facecolor()[-1], 0)
            self.assertEqual(frame.get_edgecolor(), to_rgba(edge['edgecolor']))
            self.assertEqual(frame.get_linewidth(), edge['linewidth'])

    @unittest.skipUnless(shutil.which('pdftoppm') and all(find_spec(m) for m in
                         ('reportlab', 'matplotlib', 'PIL', 'pypdf')), 'sampler export tools required')
    def test_rendered_overview_legends_and_all_segment_colors(self):
        from pypdf import PdfReader
        from PIL import Image
        try:
            book._fonts()
        except RuntimeError as exc:
            self.skipTest(str(exc))
        with tempfile.TemporaryDirectory() as tmp:
            pdf, png = book.build(tmp)
            reader = PdfReader(pdf)
            self.assertEqual(len(reader.pages), 7)
            self.assertEqual(len(reader.outline), 7)
            overview = reader.pages[0].extract_text()
            scales = book.gradients()

            def check_ramp(proof, stops, left, y, width):
                for j in range(len(stops)):
                    # Stay inside the dark frame. Interpolate at this actual
                    # pixel so steep ramps are tested against their own slope.
                    dx = max(4, min(width-4, round(width*j/(len(stops)-1))))
                    pos = dx*(len(stops)-1)/width
                    k = int(pos)
                    pair = [bytes.fromhex(c[1:]) for c in stops[k:k+2]]
                    expected = [round(a+(pos-k)*(b-a)) for a,b in zip(*pair)]
                    rgb = proof.getpixel((left+dx, y))
                    self.assertLessEqual(max(abs(a-b) for a,b in zip(rgb,expected)), 3)

            with Image.open(Path(tmp)/book.SCALES) as proof:
                self.assertGreaterEqual(proof.width, 2100)
                for kind, top in [('sequential',53),('diverging',210)]:
                    for i, row in enumerate(p for p in scales if p['kind']==kind):
                        check_ramp(proof, row['stops'], 740, 10*(top-3)+185*i, 1240)

            for idx, gradient_page in enumerate(reader.pages[5:]):
                rows = scales[idx*6:idx*6+6]
                description = gradient_page.extract_text()
                self.assertEqual(len(gradient_page['/Resources']['/Shading']), 6)
                self.assertEqual(description.count('-1 -0.5 0 0.5 1'), 2)
                subprocess.run(['pdftoppm', '-f', str(idx+6), '-l', str(idx+6), '-singlefile',
                                '-png', '-r', '254', str(pdf), str(Path(tmp)/'proof')], check=True)
                with Image.open(Path(tmp)/'proof.png') as proof:
                    for i, row in enumerate(rows):
                        stops = row['stops']
                        for word in [row['code'], row['label'], row['use'], row['note'], stops[0], stops[-1]]:
                            self.assertIn(word, description)
                        if row.get('scheme'):
                            self.assertIn(row['scheme'], description)
                        y = 49 + 39.5*i
                        check_ramp(proof, stops, 140, round(10*(y+8)), 950)
                        for x in (121.25, 164.25):
                            self.assertEqual(proof.getpixel((round(10*x), round(10*(y+2.5)))),
                                             tuple(bytes.fromhex(stops[0][1:])))
                            self.assertEqual(proof.getpixel((round(10*(x+31.5)), round(10*(y+7)))),
                                             tuple(bytes.fromhex(stops[-1][1:])))
                            if row['kind']=='diverging':
                                mid = stops[len(stops)//2]
                                self.assertIn(mid, description)
                                self.assertEqual(proof.getpixel((round(10*x), round(10*(y+11.5)))),
                                                 tuple(bytes.fromhex(mid[1:])))
            groups = book.collections({'palettes': entries()})
            with Image.open(png) as cover:
                self.assertGreaterEqual(cover.width, 2100)
                for n, (title, rows) in enumerate(groups.items()):
                    page = reader.pages[n+1].extract_text()
                    self.assertIn(title, page)
                    self.assertEqual(page.count('Sample'), 5)
                    self.assertEqual(page.count('Share (%)'), 5)
                    subprocess.run(['pdftoppm', '-f', str(n+2), '-l', str(n+2), '-singlefile',
                                    '-png', '-r', '127', str(pdf), str(Path(tmp)/'proof')], check=True)
                    with Image.open(Path(tmp)/'proof.png') as proof:
                        for j, p in enumerate(rows):
                            self.assertNotIn(p['legacy_alias'], overview)
                            self.assertNotIn(p['legacy_alias'], page)
                            for word in [p['style_code'], p['label'], p['use']]:
                                self.assertIn(word, overview)
                                self.assertIn(word, page)
                            for word in [p['brief'], *p['colors']]:
                                self.assertIn(word, page)
                            y = 41+49*j
                            for k, color in enumerate(p['colors']):
                                rgb = tuple(bytes.fromhex(color[1:]))
                                self.assertEqual(proof.getpixel((403, round(5*(y+2+k*5.7+(2.6 if k==5 else 0))))), rgb)
                                self.assertEqual(cover.getpixel((672+135*k, 490+610*n+100*j)), rgb)
                            for x, column in enumerate(zip(*book._composition(5))):
                                at = 24 + 52*(x+.56)/5.12
                                for k, value in enumerate(column):
                                    h = sum(column[:k])+value/2
                                    center = round(at*5), round((y+31*(1-h/102))*5)
                                    self.assertEqual(proof.getpixel(center), tuple(bytes.fromhex(p['colors'][k][1:])))


if __name__ == '__main__':
    unittest.main()
