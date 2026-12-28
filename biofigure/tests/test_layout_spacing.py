from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw
from test_reference_modes import load_module

spacing = load_module('layout_spacing')


def make_figure(folder, offset):
    # Same plot and legend at 10 pixels/mm. Change only the gutter.
    panel_end = 67
    legend_start = panel_end + offset
    width, height = legend_start + 25, 55
    path = Path(folder) / f'gap-{offset}.png'
    image = Image.new('RGB', (width*10, height*10), 'white')
    draw = ImageDraw.Draw(image)
    draw.line([(30, 30), (30, 519), (669, 519)], fill='#243744', width=2)
    for color, y in [('#197987', 180), ('#ae6963', 330)]:
        draw.line([(75, y+75), (201, y-15), (358, y+15), (570, y-70)], fill=color, width=4)
    for k, color in enumerate(('#197987', '#ae6963')):
        y = 140 + 40*k
        draw.rectangle([legend_start*10, y, legend_start*10+28, y+12], fill=color)
        draw.text((legend_start*10+40, y-7), f'Condition {k+1}', fill='#243744', font_size=31)
    image.save(path)
    objects = [
        {'role':'panel', 'id':'main', 'bbox_mm':[3,3,67,52]},
        {'role':'legend', 'id':'key', 'bbox_mm':[legend_start,12,width-2,22], 'panels':['main']}]
    return path, objects, {'width_mm':width, 'height_mm':height}


class LayoutSpacingTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path, self.objects, self.size = make_figure(self.tmp.name, 3)
        self.design = {'legend': {'place':'outside_right'},
                       'output_size':{'size_rationale':{'panel_count':1}}}

    def check(self):
        return spacing.check({'layout_objects':self.objects}, self.design, self.size, self.path)

    def test_close_and_remote_legends_and_declared_empty_slot(self):
        errors, values = self.check()
        self.assertEqual(errors, [])
        self.assertEqual(values[0]['value'], 3)
        self.path, self.objects, self.size = make_figure(self.tmp.name, 19)
        self.objects[1]['bbox_mm'][0] = 68  # Slot starts near the panel, actual ink does not.
        errors, values = self.check()
        self.assertEqual(values[0]['value'], 19)
        self.assertTrue(any('legend_gap_mm' in err for err in errors))
        self.objects[1]['bbox_mm'] = [68, 5, 72, 10]
        self.assertTrue(any('no visible content' in err for err in self.check()[0]))

    def test_omitted_panel_or_legend_and_no_legend(self):
        self.objects.pop()
        self.assertTrue(self.check()[0])
        self.design['legend']['place'] = 'none'
        with Image.open(self.path) as img:
            cropped = img.crop((0, 0, 700, img.height))
        cropped.save(self.path)
        self.size['width_mm'] = 70
        self.assertFalse(self.check()[0])
        self.design['output_size']['size_rationale']['panel_count'] = 2
        self.assertTrue(self.check()[0])

    def test_panel_gutter_legend_area_margin_and_exact_scope_of_exception(self):
        # Vector reviewer measurements. Sparse regions within a panel are never scored.
        self.path = Path(self.tmp.name) / 'measured.pdf'
        self.objects.append(dict(id='second', role='panel', bbox_mm=[86,3,94,52]))
        self.design['output_size']['size_rationale']['panel_count'] = 2
        self.objects[1]['bbox_mm'] = [4,4,35,50]
        errors, values = self.check()
        self.assertTrue(any('panel_gap_mm' in x for x in errors))
        self.assertTrue(any('legend_canvas_fraction' in x for x in errors))
        self.design['layout_spacing_allowances'] = [
            dict(metric='panel_gap_mm', objects=['second','main'], limit=20, basis='Reserved space for aligned tree labels')]
        errors, _ = self.check()
        self.assertFalse(any('panel_gap_mm' in x for x in errors))
        self.assertTrue(any('legend_canvas_fraction' in x for x in errors))
        self.size['height_mm'] += 20
        self.assertTrue(any('outer_margin_mm' in x for x in self.check()[0]))

    def test_manual_legend_title_and_text_measured_separately(self):
        self.design['font_contract'] = dict(minimum_final_text_pt=6,
            size_roles_pt=dict(axis_text=7.5, legend_title=7, legend_text=6.5))
        self.assertTrue(any('measure label_pt' in e for e in self.check()[0]))
        key = self.objects[1]
        key.update(label_pt=6.5, title_pt=7, title_bold=False)
        self.assertFalse(self.check()[0])
        key.update(title_pt=8, title_bold=True, label_pt=5.5)
        failures = self.check()[0]
        for phrase in ('title_pt', 'label_pt', 'regular legend title'):
            self.assertTrue(any(phrase in e for e in failures))
        key.update(label_pt=6.5, title_pt=0, title_bold=False)
        self.assertFalse(self.check()[0])

    def test_invalid_geometry_and_unsupported_override(self):
        self.objects[0]['bbox_mm'][0] = float('nan')
        self.assertTrue(self.check()[0])
        self.assertTrue(spacing.validate_allowances([dict(metric='unrestricted')]))
