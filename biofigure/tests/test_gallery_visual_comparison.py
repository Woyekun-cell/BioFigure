import hashlib
import tempfile
import unittest
from pathlib import Path

from test_reference_modes import load_module


class GalleryVisualComparisonTests(unittest.TestCase):
    def test_inspection_of_selected_gallery_image(self):
        validate = load_module('validate_checkpoints').validate_inspection_evidence
        with tempfile.TemporaryDirectory() as directory:
            ref = Path(directory) / 'gallery.png'
            ref.write_bytes(b'unit test identity fixture')
            request = dict(gallery_reference_id='selected', gallery_handoff={'figure': str(ref)})
            spec = {'reference_evidence': {'preparation_request': request}}
            observation = dict(reference_sha256=hashlib.sha256(ref.read_bytes()).hexdigest(),
                               verdict='meets-reference',
                               reference_observation='The original keeps the outlines lighter than the labels.',
                               output_observation='A narrow line surrounds the labelled horizontal bars in panel III.')

            def errors(doc, outcome='PASS', design=spec):
                evidence = {'judgment': outcome, 'gallery_visual_comparison': doc}
                return [e for e in validate(evidence, design) if 'gallery_visual_comparison' in e]

            self.assertEqual(errors(observation), [])
            for bad in [None, dict(observation, verdict='revise'), dict(observation, reference_sha256=''),
                        dict(observation, output_observation='PASS'),
                        dict(observation, output_observation=observation['reference_observation'])]:
                self.assertTrue(errors(bad))
            ref.write_bytes(b'changed')
            self.assertTrue(errors(observation))
            self.assertEqual(errors(None, 'REVISE'), [])
            self.assertEqual(errors(None, design={}), [])
