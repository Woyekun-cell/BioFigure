import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from validate_learned_reuse import validate_typography
from benchmark_core import digest


class TypographyPresetTests(unittest.TestCase):
    def setUp(self):
        self.path = ROOT / 'atlas/typography-presets.json'
        self.presets = json.loads(self.path.read_text(encoding='utf-8'))['presets']

    def test_presets_are_machine_readable_and_bounded(self):
        self.assertTrue(self.presets)
        for name, preset in self.presets.items():
            with self.subTest(preset=name):
                roles = preset['size_roles_pt']
                self.assertTrue(roles)
                self.assertTrue(all(isinstance(v, (int, float)) and v > 0 for v in roles.values()))
                self.assertTrue(preset['applies_to'])
                self.assertTrue(preset['boundary'])

    def test_validation_binds_roles_to_the_preset_file_not_prose(self):
        name, preset = next(iter(self.presets.items()))
        roles = dict(list(preset['size_roles_pt'].items())[:2])
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            layout = root / 'geometry.json'
            pdf = root / 'pdf-qa.json'
            layout.write_text(json.dumps({'font_sizes_pt': roles}))
            pdf.write_text(json.dumps({'pdf_sha256': 'p', 'effective_point_sizes': list(roles.values())}))
            lr = {'path': layout.name, 'sha256': digest(layout)}
            pr = {'path': pdf.name, 'sha256': digest(pdf)}
            contract = {'typography_contract': {
                'size_roles_pt': roles, 'selection_basis': 'Measured on the source and first output',
                'preset_reference': {'path': 'atlas/typography-presets.json',
                                     'sha256': digest(self.path), 'preset': name}}}
            receipt = {'artifacts': [lr, pr, {'path': 'plot.pdf', 'sha256': 'p'}]}
            review = {'layout_density_metrics': lr, 'pdf_font_metrics': pr,
                      'dimensions': {'typography': {'final_size_readability_reviewed': True,
                                                    'source_text_proportion_compared': True}}}
            self.assertEqual(validate_typography(contract, receipt, review, root), [])
            contract['typography_contract']['size_roles_pt'] = {key: value + 1 for key, value in roles.items()}
            self.assertTrue(any('learned preset' in error
                                for error in validate_typography(contract, receipt, review, root)))


if __name__ == '__main__':
    unittest.main()
