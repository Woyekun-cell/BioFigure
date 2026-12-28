"""Feedback is a read-only advisory snapshot, not a plotting prerequisite."""
import unittest
from unittest.mock import patch

from test_reference_modes import load_module


class FeedbackPrepareTests(unittest.TestCase):
    def setUp(self):
        self.prepare = load_module('prepare_figure')

    def test_selected_template_and_explicit_project_reach_lookup(self):
        lesson = {'id': 'example', 'summary': 'Use external labels for this template.'}
        result = {'status': 'PREFLIGHT_COMPLETE', 'code_gate': 'BLOCKED_UNTIL_CP2',
                  'request': {'project_path': '/example/project', 'task_id': 'plot-1'},
                  'selected_reference_candidates': {'planner_selected': 'CASE-123'}}
        with patch('feedback_learning.retrieve', return_value=[lesson]) as lookup:
            receipt = self.prepare.finalize_receipt(result)
        self.assertEqual(lookup.call_args.args[0]['selected_method_case_id'], 'CASE-123')
        self.assertEqual(lookup.call_args.args[0]['project_path'], '/example/project')
        self.assertEqual(receipt['feedback_lessons']['lessons'], [lesson])
        self.assertTrue(receipt['feedback_lessons']['advisory_only'])
        self.assertEqual(receipt['code_gate'], 'BLOCKED_UNTIL_CP2')

    def test_unavailable_learning_does_not_change_gate_or_status(self):
        with patch('feedback_learning.retrieve', side_effect=OSError('store unreadable')):
            receipt = self.prepare.finalize_receipt(
                {'status': 'NEEDS_SPEC', 'code_gate': 'BLOCKED', 'request': {}})
        self.assertEqual(receipt['status'], 'NEEDS_SPEC')
        self.assertEqual(receipt['code_gate'], 'BLOCKED')
        self.assertEqual(receipt['feedback_lessons']['status'], 'UNAVAILABLE')
        self.assertEqual(receipt['feedback_lessons']['lessons'], [])
        self.assertTrue(receipt['preparation_id'])


if __name__ == '__main__':
    unittest.main()
