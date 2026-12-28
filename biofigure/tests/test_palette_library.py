import csv
import hashlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]


class PaletteLibraryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'scripts').mkdir()
        shutil.copytree(ROOT / 'palettes', self.root / 'palettes')
        self.script = self.root / 'scripts/validate_palette_library.py'
        shutil.copy2(ROOT / 'scripts/validate_palette_library.py', self.script)
        self.path = self.root / 'palettes/palette-library.yaml'
        self.doc = yaml.safe_load(self.path.read_text())

    def run_validator(self):
        self.path.write_text(yaml.safe_dump(self.doc, sort_keys=False))
        return subprocess.run([sys.executable, str(self.script)], capture_output=True, text=True)

    def test_current_library_and_declared_defaults_are_valid(self):
        result = self.run_validator()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_missing_semantic_default_is_rejected(self):
        del self.doc['default_palettes']['diverging']
        result = self.run_validator()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('all three semantic kinds', result.stdout)

    def test_nonfinite_position_with_matching_hash_is_rejected(self):
        table = self.root / 'palettes/bright-luts.csv'
        with table.open() as stream:
            reader = csv.DictReader(stream)
            fields, rows = reader.fieldnames, list(reader)
        rows[2]['position'] = 'nan'
        with table.open('w') as stream:
            writer = csv.DictWriter(stream, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)
        digest = hashlib.sha256(table.read_bytes()).hexdigest()
        for item in self.doc['palettes']:
            if item.get('lookup_table', {}).get('path') == 'palettes/bright-luts.csv':
                item['lookup_table']['sha256'] = digest
        result = self.run_validator()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('evenly sampled', result.stdout)

    def test_lookup_corruption_is_rejected(self):
        with (self.root / 'palettes/bright-luts.csv').open('a') as stream:
            stream.write('\n')
        result = self.run_validator()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('SHA256 mismatch', result.stdout)


if __name__ == '__main__':
    unittest.main()
