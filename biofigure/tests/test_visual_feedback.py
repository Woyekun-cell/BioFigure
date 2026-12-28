"""Adaptive feedback must bind observations and reject scientific/style regressions."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PATH = ROOT / 'scripts/visual_feedback.py'


class VisualFeedbackTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not PATH.exists():
            cls.module = None
            return
        spec = importlib.util.spec_from_file_location('visual_feedback_test', PATH)
        cls.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.module)

    def setUp(self):
        self.assertIsNotNone(self.module, 'adaptive visual feedback implementation is missing')
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for name, color in [('reference', 'steelblue'), ('draft', 'white')]:
            Image.new('RGB', (160, 100), color).save(self.root / (name + '.png'))
        self.write_metrics('metrics.json', {'cell_mm': 3.0, 'font_pt': 7.0,
                                    'keys': ['L1', 'L2'], 'palette': ['#567890']})
        self.contract = {'policy_id': 'adaptive-visual-feedback-v1', 'max_revisions': 2,
                         'reference': self.bind('reference.png'),
                         'signature_inventory': {'chart_type': 'aligned heatmaps',
                              'motifs': ['shared keys', 'separate semantic colorbars']},
                         'measurements': [{'id': 'reference-body', 'bbox': [0.1, 0.1, 0.9, 0.9],
                              'method': 'reference-observation', 'observation': 'Heatmap bodies share aligned columns.'}]}

    def write(self, name, value):
        p = self.root / name
        p.write_text(json.dumps(value))
        return p

    def write_metrics(self, name, values, artifact='draft.png'):
        return self.write(name, {**values, 'artifact': self.bind(artifact)})

    def bind(self, name):
        p = self.root / name
        return {'path': str(p), 'sha256': self.module.digest(p)}

    def review(self, iteration=0):
        return {'iteration': iteration, 'contract': self.contract,
                'draft': self.bind('draft.png'), 'metrics': self.bind('metrics.json'),
                'input_fingerprint': 'a' * 64,
                'reviewer': {'type': 'model', 'id': 'test-observer', 'artifact_opened': True,
                             'observation': 'Protocol fixture, not actual visual acceptance.'},
                'scientific': {'status': 'PASS', 'evidence': 'Protocol fixture with separately checked data.'},
                'verdict': 'PASS', 'defects': [],
                'preserve': [{'metric': 'cell_mm', 'tolerance': 0.01, 'reason': 'Cells are physically square.'},
                             {'metric': 'keys', 'reason': 'Shared scientific IDs are aligned.'}]}

    def test_contract_rejects_nonfinite_or_outside_box(self):
        for box in ([0, 0, 1.1, 1], [0, 0, float('nan'), 1], [0.5, 0, 0.1, 1]):
            c = copy.deepcopy(self.contract); c['measurements'][0]['bbox'] = box
            self.assertTrue(self.module.validate_contract(c))

    def test_pixels_are_measured_and_hash_bound(self):
        r = self.module.measure_regions(self.root / 'reference.png', [
            {'id': 'fill', 'bbox': [0, 0, 1, 1], 'method': 'flat-color'}])
        self.assertEqual(r['source']['sha256'], self.bind('reference.png')['sha256'])
        self.assertEqual(r['regions'][0]['color_hex'], '#4682B4')
        self.assertGreater(r['regions'][0]['confidence'], 0.9)

    def test_background_only_color_is_unavailable(self):
        r = self.module.measure_regions(self.root / 'draft.png', [
            {'id': 'fill', 'bbox': [0, 0, 1, 1], 'method': 'flat-color'}])
        self.assertIsNone(r['regions'][0]['color_hex'])
        self.assertEqual(r['regions'][0]['confidence'], 0)

    def test_clean_review_accepts_without_forced_repetition(self):
        r = self.module.evaluate_review(self.review())
        self.assertEqual(r['action'], 'accept', r)
        self.assertEqual(r['status'], 'PASS')
        self.assertEqual(r['preserve']['cell_mm']['value'], 3)

    def test_scientific_failure_vetoes_clean_visual_review(self):
        r = self.review(); r['scientific']['status'] = 'FAIL'
        result = self.module.evaluate_review(r)
        self.assertEqual(result['status'], 'FAIL')
        self.assertEqual(result['action'], 'stop')

    def test_defect_requires_real_box_and_repair(self):
        r = self.review(); r['verdict'] = 'REVISE'
        r['defects'] = [{'id': 'overlap', 'bbox': [0, 0, 1, 1], 'issue': 'Tick labels overlap',
                         'fix': 'Increase label band', 'severity': 'major'}]
        result = self.module.evaluate_review(r)
        self.assertEqual(result['action'], 'revise')
        r['defects'][0]['bbox'] = [0, 0, 2, 2]
        self.assertEqual(self.module.evaluate_review(r)['status'], 'INVALID')

    def test_pass_with_unresolved_defects_is_invalid(self):
        r = self.review(); r['defects'] = [{'id': 'x', 'bbox': [0, 0, 1, 1],
            'issue': 'clipped', 'fix': 'reserve margin', 'severity': 'hard'}]
        self.assertEqual(self.module.evaluate_review(r)['status'], 'INVALID')

    def test_stale_draft_hash_is_invalid(self):
        r = self.review(); Image.new('RGB', (160, 100), 'red').save(self.root / 'draft.png')
        self.assertEqual(self.module.evaluate_review(r)['status'], 'INVALID')

    def revise_review(self, iteration=0):
        r = self.review(iteration); r['verdict'] = 'REVISE'
        r['defects'] = [{'id': 'overlap', 'bbox': [0, 0, 1, 1], 'severity': 'major',
                         'issue': 'Labels overlap', 'fix': 'Increase label band'}]
        return r

    def revised(self):
        prior = self.module.evaluate_review(self.revise_review())
        Image.new('RGB', (160, 100), 'navy').save(self.root / 'next.png')
        values = json.loads((self.root/'metrics.json').read_text())
        self.write_metrics('next-metrics.json', values, 'next.png')
        r = self.review(1); r['draft'] = self.bind('next.png')
        r['metrics'] = self.bind('next-metrics.json')
        return r, prior

    def test_preserve_items_are_rechecked_on_changed_draft(self):
        r, prior = self.revised()
        self.write_metrics('next-metrics.json', {'cell_mm': 2, 'font_pt': 7, 'keys': ['L1', 'L2']}, 'next.png')
        r['metrics'] = self.bind('next-metrics.json')
        result = self.module.evaluate_review(r, prior)
        self.assertEqual(result['status'], 'REVISE')
        self.assertIn('cell_mm', ' '.join(result['regressions']))

    def test_lost_preserved_metric_cannot_be_silently_dropped(self):
        r, prior = self.revised(); r['preserve'] = []
        self.write_metrics('next-metrics.json', {'cell_mm': 3}, 'next.png'); r['metrics'] = self.bind('next-metrics.json')
        self.assertIn('keys', ' '.join(self.module.evaluate_review(r, prior)['regressions']))

    def test_categorical_keys_cannot_change_during_visual_repair(self):
        r, prior = self.revised()
        self.write_metrics('next-metrics.json', {'cell_mm': 3, 'keys': ['L2', 'L1']}, 'next.png'); r['metrics'] = self.bind('next-metrics.json')
        self.assertNotEqual(self.module.evaluate_review(r, prior)['status'], 'PASS')

    def test_changed_inputs_require_new_workflow(self):
        r, prior = self.revised(); r['input_fingerprint'] = 'b' * 64
        self.assertEqual(self.module.evaluate_review(r, prior)['status'], 'INVALID')

    def test_unchanged_revision_and_iteration_skip_are_invalid(self):
        prior = self.module.evaluate_review(self.revise_review())
        for n in (1, 3):
            r = self.review(n)
            self.assertEqual(self.module.evaluate_review(r, prior)['status'], 'INVALID')

    def test_budget_exhaustion_never_returns_pass(self):
        previous = None
        for n, color in enumerate(('red', 'navy', 'green')):
            Image.new('RGB', (160, 100), color).save(self.root/f'round-{n}.png')
            self.write_metrics(f'metrics-{n}.json', {'cell_mm': 3, 'keys': ['L1', 'L2']}, f'round-{n}.png')
            r = self.revise_review(n); r['draft'] = self.bind(f'round-{n}.png')
            r['metrics'] = self.bind(f'metrics-{n}.json')
            previous = self.module.evaluate_review(r, previous)
        self.assertEqual(previous['action'], 'stop')
        self.assertEqual(previous['status'], 'REVISE_EXHAUSTED')

    def test_metrics_from_another_draft_are_invalid(self):
        r, prior = self.revised(); r['metrics'] = prior['metrics']
        result = self.module.evaluate_review(r, prior)
        self.assertEqual(result['status'], 'INVALID')
        self.assertIn('metrics', ' '.join(result['errors']))

    def test_revision_requires_previous_receipt(self):
        r = self.review(1)
        self.assertEqual(self.module.evaluate_review(r)['status'], 'INVALID')

    def test_cannot_continue_after_clean_pass(self):
        r, _ = self.revised()
        prior = self.module.evaluate_review(self.review())
        self.assertEqual(self.module.evaluate_review(r, prior)['status'], 'INVALID')

    def test_malformed_previous_receipts_fail_without_crash(self):
        r, prior = self.revised()
        for changes in ({'iteration': '0'}, {'draft': []},
                        {'preserve': {'cell_mm': {}}}, {'preserve': []}):
            with self.subTest(changes=changes):
                bad = copy.deepcopy(prior); bad.update(changes)
                self.assertEqual(self.module.evaluate_review(r, bad)['status'], 'INVALID')

    def test_valid_revision_chain_passes_final_hook(self):
        r, prior = self.revised()
        receipt = self.module.evaluate_review(r, prior)
        self.assertEqual(receipt['status'], 'PASS', receipt['errors'])
        self.write('receipt.json', receipt)
        self.assertEqual(self.module.validate_final_feedback(self.bind('receipt.json'),
            self.root/'next.png', self.contract), [])

    def test_missing_or_stale_metric_artifact_binding_is_invalid(self):
        for artifact in (None, [], {'path': str(self.root/'draft.png'), 'sha256': '0'*64}):
            with self.subTest(artifact=artifact):
                self.write('metrics.json', {'cell_mm': 3, 'keys': ['L1', 'L2'], 'artifact': artifact})
                self.assertEqual(self.module.evaluate_review(self.review())['status'], 'INVALID')

    def test_stale_prior_metric_file_invalidates_chain(self):
        r, prior = self.revised()
        self.write_metrics('metrics.json', {'cell_mm': 1, 'keys': ['L1', 'L2']})
        self.assertEqual(self.module.evaluate_review(r, prior)['status'], 'INVALID')

    def test_malformed_review_fields_fail_without_crash(self):
        for changes in ({'verdict': []}, {'draft': []}, {'scientific': {'status': []}},
                        {'reviewer': {'type': []}}):
            with self.subTest(changes=changes):
                r = self.review(); r.update(changes)
                self.assertEqual(self.module.evaluate_review(r)['status'], 'INVALID')

    def test_comparison_does_not_mutate_scientific_artifact(self):
        before = self.bind('draft.png')['sha256']
        out = self.root / 'view'
        self.module.compose_review(self.root / 'reference.png', self.root / 'draft.png', out,
             [{'bbox': [0.1, 0.1, 0.5, 0.5], 'issue': 'fixture'}])
        self.assertTrue((out / 'comparison.png').is_file())
        self.assertTrue((out / 'annotated.png').is_file())
        self.assertEqual(self.bind('draft.png')['sha256'], before)

    def test_invalid_metric_document_is_reported_without_crash(self):
        for value in ([], None, {'cell_mm': float('nan')}):
            self.write('metrics.json', value)
            self.assertEqual(self.module.evaluate_review(self.review())['status'], 'INVALID')

    def test_final_receipt_must_match_current_draft_and_contract(self):
        receipt = self.module.evaluate_review(self.review())
        self.write('receipt.json', receipt)
        self.assertEqual(self.module.validate_final_feedback(self.bind('receipt.json'),
            self.root/'draft.png', self.contract), [])
        Image.new('RGB', (160, 100), 'red').save(self.root/'draft.png')
        self.assertTrue(self.module.validate_final_feedback(self.bind('receipt.json'),
            self.root/'draft.png', self.contract))

    def test_retired_profile_cannot_reactivate_workflow(self):
        import sys
        sys.path.insert(0, str(ROOT/'scripts'))
        from route_figure import route
        request = {'primary_domain': 'single-cell-spatial', 'primary_role': 'comparison',
                   'backend': 'R', 'deliverable': 'paper-pdf', 'reference_mode': 'reference-guided',
                   'visual_feedback_profile': 'adaptive'}
        for value in ('adaptive', 'unbounded', None):
            with self.subTest(value=value):
                request['visual_feedback_profile'] = value
                with self.assertRaisesRegex(ValueError, 'retired'):
                    route(request)
        request.pop('visual_feedback_profile')
        self.assertNotIn('references/visual-feedback.md', route(request)['modules'])

    def test_cp2_rejects_retired_request_and_contract(self):
        import sys, yaml
        sys.path.insert(0, str(ROOT/'scripts'))
        from validate_design_spec import validate
        schema = yaml.safe_load((ROOT/'schemas/figure-design-spec.schema.yaml').read_text())
        for doc in ({'reference_evidence': {'preparation_request': {'visual_feedback_profile': 'adaptive'}}},
                    {'visual_feedback_contract': self.contract}, {'visual_feedback_contract': None}):
            self.assertTrue(any('retired' in x for x in validate(doc, schema)))

    def test_cp4_rejects_retired_contract_or_orphaned_receipt(self):
        import sys
        sys.path.insert(0, str(ROOT/'scripts'))
        from validate_checkpoints import validate_inspection_evidence
        for document, design in (({}, {'visual_feedback_contract': self.contract}),
                                 ({'visual_feedback_receipt': None}, {})):
            errors = validate_inspection_evidence(document, design)
            self.assertTrue(any('retired' in x for x in errors), errors)

    def test_retired_cli_does_not_issue_new_receipts(self):
        import subprocess, sys
        output = self.root/'receipt.json'
        result = subprocess.run([sys.executable, str(PATH), 'review',
            str(self.write('review.json', self.review())), '--output', str(output)],
            text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('retired', result.stderr)
        self.assertFalse(output.exists())


if __name__ == '__main__':
    unittest.main()
