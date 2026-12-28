"""The advisory palette API and the standalone CLI use the same calculations."""
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1] / 'scripts'
sys.path.insert(0, str(SCRIPTS))
from palette_check import evaluate


class PaletteDiagnosticsTests(unittest.TestCase):
    colors = ['#4477AA', '#EE6677', '#4477AA']

    def cli(self, *args, isolated=False):
        return subprocess.run([sys.executable, *(['-I', '-S'] if isolated else []),
                               str(SCRIPTS / 'palette_check.py'), '--colors', *self.colors, *args],
                              text=True, capture_output=True)

    def test_api_and_cli_agree_in_the_current_environment(self):
        result = self.cli('--kind', 'categorical', '--background', '#FCFCFC', '--warning-distance', '12')
        try:
            report = evaluate(tuple(self.colors), background='#FCFCFC', warning_distance=12)
        except ImportError:
            self.assertEqual(result.returncode, 2)
            self.assertIn('missing optional diagnostic dependency', result.stderr)
            return
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), report)
        self.assertFalse(report['certifies_accessibility'])
        self.assertEqual(report['input_colors'], self.colors)
        self.assertEqual(set(report['views']), {'normal', 'grayscale', 'deutan_50', 'deutan_100',
                                                'protan_50', 'protan_100', 'tritan_100'})
        for view in report['views'].values():
            self.assertEqual(view['closest_pair']['indices_zero_based'], [0, 2])
            self.assertAlmostEqual(view['closest_pair']['distance'], 0.0, delta=1e-10)
        self.assertTrue(any('colors 1/3' in text for text in report['warnings']))
        for kind in ('sequential', 'diverging'):
            gradient = evaluate(self.colors, kind)
            self.assertTrue(all(view['closest_pair'] is None for view in gradient['views'].values()))

    def test_missing_optional_dependencies_do_not_exit_in_the_api(self):
        with patch.dict(sys.modules, {'colorspacious': None}):
            with self.assertRaises(ImportError):
                evaluate(self.colors)
        result = self.cli(isolated=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn('missing optional diagnostic dependency', result.stderr)
        self.assertEqual(result.stdout, '')

    def test_bad_inputs_rejected_before_loading_optional_dependencies(self):
        for options in [dict(colors=[]), dict(colors=['#FFFFFF', '#000000'], kind='diverging'),
                        dict(colors=self.colors, kind='unknown'), dict(colors=['#ffffff', None]),
                        dict(colors=self.colors, warning_distance=float('nan')),
                        dict(colors=self.colors, background='#fff')]:
            with self.subTest(options=options), self.assertRaises(ValueError):
                evaluate(**options)
        result = self.cli('--warning-distance', 'nan')
        self.assertEqual(result.returncode, 2)
        self.assertIn('warning-distance must be finite', result.stderr)
