"""Scientific data boundaries, without asserting model chart-choice quality."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'scripts/profile_figure_data.py'
spec = importlib.util.spec_from_file_location('data_profile', SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class DataProfileTests(unittest.TestCase):
    def run_profile(self, content, suffix='.csv', **kwargs):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / ('data' + suffix)
            path.write_text(content, encoding='utf-8-sig')
            return module.profile(path, **kwargs)

    def test_technical_rows_not_biological_n(self):
        result = self.run_profile('id,group,y\na,A,1\na,A,2\nb,A,3\nb,A,4\n',
                                  groups=['group'], unit='id')
        self.assertEqual(result['groups'][0]['rows'], 4)
        self.assertEqual(result['groups'][0]['unique_declared_units'], 2)
        self.assertEqual(result['groups'][0]['extra_rows_per_unit_group_key'], 2)

    def test_numeric_id_not_auto_measurement(self):
        result = self.run_profile('id,y\n001,3\n002,4\n')
        self.assertEqual(result['columns']['id']['semantic_role'], 'unresolved')
        self.assertIsNone(result['unique_declared_units_total'])

    def test_paired_rows_count_subjects_once_globally(self):
        result = self.run_profile('id,time,y\na,0,1\na,1,2\nb,0,3\nb,1,4\n',
                                  groups=['time'], unit='id')
        self.assertEqual(result['unique_declared_units_total'], 2)
        self.assertEqual([x['unique_declared_units'] for x in result['groups']], [2, 2])

    def test_summary_table_not_reconstructed(self):
        result = self.run_profile('group,mean,SD,n\nA,5,1,10\nB,8,2,10\n')
        self.assertEqual(result['rows'], 2)
        self.assertIsNone(result['unique_declared_units_total'])
        self.assertNotIn('recommended', result)

    def test_na_label_preserved_unless_declared(self):
        text = 'group,y\nNA,0\nB,\n'
        default = self.run_profile(text)
        explicit = self.run_profile(text, missing_tokens=['NA'])
        self.assertEqual(default['columns']['group']['missing_rows'], 0)
        self.assertEqual(explicit['columns']['group']['missing_rows'], 1)
        self.assertEqual(default['columns']['y']['finite_numeric_summary']['zeros'], 1)

    def test_tsv_nonfinite_and_missing_units(self):
        result = self.run_profile('id\ty\na\tInf\n\tNaN\nb\t-2\n', suffix='.tsv', unit='id')
        self.assertEqual(result['columns']['y']['nonfinite_numeric_rows'], 2)
        self.assertEqual(result['groups'][0]['missing_unit_rows'], 1)
        self.assertEqual(result['columns']['y']['finite_numeric_summary']['min'], -2)

    def test_malformed_input_rejected(self):
        for text in ['', 'x,x\n1,2\n', 'x,y\n1\n', 'x,y\n', ',x\n1,2\n']:
            with self.subTest(text=text), self.assertRaises(ValueError):
                self.run_profile(text)

    def test_unknown_group_rejected(self):
        with self.assertRaisesRegex(ValueError, 'unknown column'):
            self.run_profile('x\n1\n', groups=['group'])

    def test_chart_advice_uses_observed_units_and_sampling_design(self):
        text = 'id,visit,y\na,0,0\na,1,9\nb,0,4\nb,1,\n'
        roles = dict(groups=['visit'], unit='id', value='y')
        paired = self.run_profile(text, sampling='repeated', **roles)
        self.assertEqual(paired['chart_decision']['recommended'], 'unit-linked-points')
        self.assertEqual(paired['groups'][1]['observed_response_units'], 1)
        self.assertEqual(paired['groups'][0]['response_distribution']['q25'], 1)
        conflict = self.run_profile(text, sampling='independent', **roles)
        self.assertEqual(conflict['chart_decision']['status'], 'needs_context')
        self.assertIsNone(conflict['chart_decision']['gallery_query'])

    def test_chart_advice_summary_sparse_and_dense(self):
        args = dict(groups=['g'], value='y')
        summary = self.run_profile('g,y\nA,1\nB,3\n', sampling='summary', **args)
        self.assertEqual(summary['chart_decision']['recommended'], 'summary-points')
        text = 'id,g,y\n' + ''.join(f'{i},{i%2},{i%3}\n' for i in range(80))
        args.update(unit='id', sampling='independent')
        dense = self.run_profile(text, **args)
        self.assertEqual(dense['chart_decision']['recommended'], 'empirical-cdf')
        sparse = self.run_profile(text + '81,C,0\n', **args)
        self.assertEqual(sparse['chart_decision']['recommended'], 'unit-points')


class JoinPreflightTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.left = Path(directory.name) / 'measurements.csv'
        self.right = Path(directory.name) / 'metadata.tsv'

    def write_tables(self, left, right):
        self.left.write_text(left, encoding='utf-8-sig')
        self.right.write_text(right, encoding='utf-8')

    def test_composite_many_to_one_preserves_exact_keys_order_and_unused_lookup(self):
        self.write_tables(
            'sample,visit,value\n"patient,001",week2,1\npatient-2,week1,2\n"patient,001",week2,3\n',
            'id\ttime\tbatch\npatient-2\tweek1\tB\npatient,001\tweek2\tA\npatient,001\tweek1\tC\n'
            'unused\tweek3\tU\nunused\tweek3\tV\n\tweek1\tU\n',
        )
        before = (self.left.read_bytes(), self.right.read_bytes())
        result = module.join_preflight(self.left, self.right, [('sample', 'id'), ('visit', 'time')])
        self.assertEqual(result['status'], 'READY')
        self.assertEqual(result['left']['duplicate_keys'], 1)
        self.assertEqual(result['right']['empty_key_rows'], 1)
        self.assertEqual(result['matches'], {'matched_left_rows': 3, 'unmatched_left_rows': 0,
                                            'ambiguous_left_rows': 0, 'unused_right_rows': 3,
                                            'unused_right_duplicate_keys': 1})
        self.assertEqual({w['code'] for w in result['warnings']},
                         {'right_empty_key_rows', 'unused_right_rows', 'unused_right_duplicate_keys'})
        self.assertNotIn('patient,001', json.dumps(result))
        self.assertEqual((self.left.read_bytes(), self.right.read_bytes()), before)

    def test_empty_unmatched_and_ambiguous_keys_are_distinct_blockers(self):
        self.write_tables('id,panel\nmatch,yes\nmatch,yes\n001,yes\n   ,yes\nNA,yes\nother,\n'
                          'match ,yes\nleft-case,Yes\n',
                          'id\tpanel\nmatch\tyes\nmatch\tyes\n1\tyes\nNA\tyes\nleft-case\tyes\n')
        result = module.join_preflight(self.left, self.right, [('id', 'id'), ('panel', 'panel')], ['NA'])
        self.assertEqual(result['status'], 'BLOCKED')
        self.assertEqual(result['left']['empty_key_rows'], 3)
        self.assertEqual(result['matches']['ambiguous_left_rows'], 2)
        self.assertEqual(result['matches']['unmatched_left_rows'], 3)
        self.assertEqual({b['code'] for b in result['blockers']},
                         {'left_empty_key_rows', 'left_unmatched_rows', 'referenced_right_key_duplicates'})

    def test_missing_columns_do_not_report_a_false_zero_match(self):
        self.write_tables('value\n1\n', 'id\tbucket\na\tT\n')
        result = module.join_preflight(self.left, self.right, [('sample', 'id'), ('time', 'visit')])
        self.assertEqual(result['status'], 'BLOCKED')
        self.assertEqual(result['left']['missing_key_columns'], ['sample', 'time'])
        self.assertEqual(result['right']['missing_key_columns'], ['visit'])
        self.assertIsNone(result['left']['empty_key_rows'])
        self.assertIsNone(result['matches'])

    def test_header_only_table_does_not_produce_false_readiness(self):
        self.write_tables('sample\n', 'id\na\n')
        result = module.join_preflight(self.left, self.right, [('sample', 'id')])
        self.assertIn({'code': 'left_no_data_rows'}, result['blockers'])
        self.write_tables('sample\na\n', 'id\n')
        result = module.join_preflight(self.left, self.right, [('sample', 'id')])
        self.assertEqual(result['status'], 'BLOCKED')
        self.assertEqual(result['matches']['unmatched_left_rows'], 1)

    def test_cli_preserves_profile_and_returns_machine_readable_blocker(self):
        self.write_tables('id,value\nprivate-unit,1\n', 'sample_id\nother\n')
        command = [sys.executable, str(SCRIPT), str(self.left)]
        legacy = subprocess.run(command, check=True, capture_output=True, text=True)
        self.assertEqual(json.loads(legacy.stdout)['schema'], 'biofigure.data-profile.v1')
        joined = command + ['--join-to', str(self.right), '--join-key', 'id', 'sample_id']
        result = subprocess.run(joined, capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(json.loads(result.stdout)['status'], 'BLOCKED')
        self.assertNotIn('private-unit', result.stdout + result.stderr)
        self.right.write_text('sample_id\nprivate-unit\n', encoding='utf-8')
        result = subprocess.run(joined, check=True, capture_output=True, text=True)
        self.assertEqual(json.loads(result.stdout)['status'], 'READY')

    def test_malformed_table_and_reused_key_declarations_are_rejected(self):
        self.write_tables('id,value\na,1\n', 'sample_id\tcondition\nb\n')
        with self.assertRaisesRegex(ValueError, 'right table: ragged'):
            module.join_preflight(self.left, self.right, [('id', 'sample_id')])
        with self.assertRaisesRegex(ValueError, 'only once'):
            module.join_preflight(self.left, self.right, [('id', 'sample_id'), ('id', 'condition')])


if __name__ == '__main__':
    unittest.main()
