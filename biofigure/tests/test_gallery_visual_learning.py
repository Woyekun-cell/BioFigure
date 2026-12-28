"""Regression coverage for visual observations bound to particular image versions."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import gallery_visual_learning as learning
from gallery_handoff import validate


class VisualStudyTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        public = root / 'public.json'
        local = root / 'local.json'
        def index(key, hashes, aliases):
            return json.dumps({'cards': {key: {'id': key, 'image_hashes': hashes,
                'reading': 'heatmap.md', 'observation': key, 'measured': {}}}, 'aliases': aliases})
        public.write_text(index('fig', ['web', 'thumb'], {}))
        local.write_text(index('fig-local', ['raw'], {'FIG': ['fig', 'fig-local'], 'fig': ['fig-local']}))
        patched = patch.object(learning, 'INDEXES', (public, local))
        patched.start()
        self.addCleanup(patched.stop)

    def test_same_id_different_rasters_select_distinct_notes(self):
        for key, image, expected in [('fig','web','fig'), ('FIG','thumb','fig'),
                                    ('FIG','raw','fig-local'), ('fig','raw','fig-local')]:
            self.assertEqual(learning.visual_study(key, image)['id'], expected)
        self.assertIsNone(learning.visual_study('fig', 'changed'))
        self.assertIsNone(learning.visual_study('other', 'web'))

    def test_cp2_requires_selected_observation_digest(self):
        study = learning.visual_study('fig', 'web')
        selection = dict(gallery_id='fig', visual_study=study, available={'code':0,'data':0}, code=[],data=[])
        review = dict(gallery_id='fig', decision='independent', figure_opened=True, code_observation='No script registered.',
                      data_compatibility='Both matrices have sample IDs.', design_reason='Use aligned sample columns.')
        spec = {'reference_evidence': {'gallery_review': review}}
        self.assertTrue(validate(selection, spec))
        review['visual_study_sha256'] = study['record_sha256']
        self.assertEqual(validate(selection, spec), [])
        review['visual_study_sha256'] = learning.visual_study('fig','raw')['record_sha256']
        self.assertTrue(validate(selection, spec))
