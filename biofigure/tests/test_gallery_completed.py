"""Only current project registrations can supply local Gallery previews and handoffs."""
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import gallery_completed as local


class CompletedGalleryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve() / 'project'
        self.catalog = self.root / 'docs/reproductions/catalog.json'
        for context in (patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.root / 'unrelated.sqlite')),
                        patch.multiple(local, PROJECT=self.root, CATALOG=self.catalog)):
            context.start()
            self.addCleanup(context.stop)
        self.figure = self.write('work/study/figure.png', b'preview')
        self.code = self.write('work/study/draw.R', b'print(1)')
        self.data = self.write('work/study/observations.tsv', b'x\ty\n1\t2\n')
        self.card = dict(id='LOCAL-001', status='completed-reproduction', title='Trajectory',
                         image=str(self.figure), scripts=['work/study/draw.R'], inputs=[str(self.data)],
                         types=['heatmap'], primary_family='heatmap', method_ids=['study-method'],
                         variants=[{'id': 'extra-variant'}])
        self.save(self.card)
        self.write('tools/reproduction_labels.json', {'entries': {
            self.card['id']: {'chart': {'zh': '时序热图', 'en': 'Trajectory heatmap'},
                              'tags': [{'zh': '时间', 'en': 'Time course'}]}}})

    def save(self, *entries):
        return self.write('docs/reproductions/catalog.json', {'focused': entries})

    def write(self, name, data):
        target = self.root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data if isinstance(data, bytes) else json.dumps(data).encode())
        return target

    def handoff(self):
        row, = local.completed_rows()
        card = local.completed_card(row, self.figure)
        fields = dict(catalog=card['completed_catalog'], figure=str(self.figure),
                      completed_binding=card['completed_binding'], **card['resources'])
        return {'gallery_reference_id': row['id'], 'gallery_handoff': fields}

    def test_stable_ids_bilingual_labels_and_separate_crop_identity(self):
        self.write('results/reproductions/gallery-panel-splits/github-panels.json',
                   {'sources': {'LOCAL-001': {'panels': [{'panel': 'a'}]}}})
        self.save(self.card, dict(self.card, id='unfinished', status='unreleased'),
                  dict(self.card, id='withdrawn', hide_in_focus_default=True))
        row, = local.completed_rows()
        self.assertEqual(row['chart']['zh'], '时序热图')
        self.assertIn('Time course', row['keywords'])
        self.assertIn(hashlib.sha256(b'LOCAL-001').hexdigest()[:20], row['_aliases'])
        self.assertEqual(row['_panel_ids'], [hashlib.sha256(b'LOCAL-001::panel-a').hexdigest()[:20]])
        self.assertFalse(set(row['_aliases']) & set(row['_panel_ids']))
        self.assertEqual(row['_image'], self.figure)
        self.assertNotIn(str(self.root), str(row['resources']))
        self.assertFalse((self.root / 'unrelated.sqlite').exists())

    def test_handoff_validates_all_bound_files_and_metadata(self):
        request = self.handoff()
        selection = local.completed_selection(request)
        self.assertEqual(selection['available'], {'code': 1, 'data': 1})
        self.assertEqual(selection['code'][0]['path'], str(self.code))
        self.assertEqual(selection['data'][0]['sha256'], hashlib.sha256(self.data.read_bytes()).hexdigest())
        for path in [self.figure, self.code, self.data, self.catalog]:
            with self.subTest(path=path):
                raw = path.read_bytes()
                path.write_bytes(raw + b' ')
                with self.assertRaisesRegex(ValueError, 'Changed'):
                    local.completed_selection(request)
                path.write_bytes(raw)

    def test_rejects_unregistered_substitutions_and_omissions(self):
        request = self.handoff()
        for field, value in [('figure', str(self.code)), ('catalog', '/other/catalog.json'),
                             ('code', []), ('data', [str(self.code)]), ('completed_binding', None)]:
            bad = dict(request['gallery_handoff'], **{field: value})
            with self.assertRaises(ValueError):
                local.completed_selection(dict(request, gallery_handoff=bad))
        with self.assertRaises(ValueError):
            local.completed_selection(dict(request, gallery_reference_id='other-card'))
        with self.assertRaises(ValueError):
            local.completed_card(local.completed_rows()[0], self.data)

    def test_only_explicit_embedded_inputs_are_usable(self):
        for kind, expected in [('package-example-or-public-data', 'incomplete'),
                               ('in-script-simulation', 'embedded')]:
            self.save(dict(self.card, inputs=[], input_kind=kind))
            row, = local.completed_rows()
            self.assertEqual(local.completed_card(row, self.figure)['material_status'], expected)

    def test_excluded_methods_and_assets_are_not_usable(self):
        self.write('biofigure/atlas/gallery-user-exclusions.json', {'excluded_ids': ['study-method']})
        self.assertEqual(local.completed_rows(), [])
        self.write('biofigure/atlas/gallery-user-exclusions.json', {})
        self.write('biofigure/atlas/reproduction-progress-overrides.json',
                   {'excluded_artifact_sha256': [hashlib.sha256(self.figure.read_bytes()).hexdigest()]})
        with self.assertRaisesRegex(ValueError, 'Excluded'):
            self.handoff()

    def test_an_older_artifact_hash_is_not_the_current_image_hash(self):
        self.save(dict(self.card, primary_artifact_sha256='a' * 64))
        with self.assertRaisesRegex(ValueError, 'changed'):
            self.handoff()
        self.save(dict(self.card, primary_artifact='work/old.png', primary_artifact_sha256='a' * 64))
        self.assertIsNone(local.completed_rows()[0]['_image_sha256'])
        self.handoff()

    def test_outside_files_and_disguised_links_are_blocked(self):
        outside = self.root.parent / 'unrelated.png'
        outside.write_bytes(b'secret')
        for path in [str(outside), '../unrelated.png', '.hidden/credentials']:
            self.save(dict(self.card, inputs=[path]))
            self.assertEqual(local.completed_rows(), [])
        link = self.root / 'work/study/link'
        try:
            link.symlink_to(outside)
        except OSError:
            self.skipTest('symlinks unavailable')
        self.save(dict(self.card, image=str(link)))
        self.assertEqual(local.completed_rows(), [])
        self.save(dict(self.card, inputs=[str(link)]))
        with self.assertRaisesRegex(ValueError, 'outside'):
            self.handoff()


if __name__ == '__main__':
    unittest.main()
