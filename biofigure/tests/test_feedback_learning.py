import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import feedback_learning as m


class FeedbackLearning(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.store = Path(self.temp.name) / 'store'
        self.packet = dict(user_instruction='Move this legend outside.', task_id='task1',
                           scope='template', scope_key='CASE1', correction='Reserve an external legend column.',
                           figure_family='matrix')
        self.lesson = dict(summary='Use the accepted external legend.',
                           applicability='CASE1 with the same category count; inspect new data.',
                           validation='Compared accepted final PNG/PDF; labels readable.', user_acceptance=True,
                           acceptance_evidence=dict(quote='This version is good.', source='test-conversation/message-2'))

    def queue(self, **overrides):
        return m.enqueue(dict(self.packet, **overrides), self.store)['id']

    def publish(self, **overrides):
        identifier = self.queue(**overrides)
        m.publish(identifier, self.lesson, self.store)
        return identifier

    def test_profile_isolation_explicit_legacy_read_and_pending_status(self):
        first = Path(self.temp.name) / 'first.sqlite'
        second = first.with_name('second.sqlite')
        legacy = self.publish()
        request = dict(gallery_reference_id='CASE1', figure_family='matrix')
        with patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(first)):
            self.assertEqual(m.retrieve(request), [])
            self.assertFalse(first.with_name('first.sqlite.feedback').exists())
            pending = m.enqueue(self.packet)['id']
            m.accept(pending, 'yes', 'test')
            self.assertEqual(m.list_records()[0]['status'], 'pending')
            self.assertEqual(m.retrieve(request), [])
            self.assertTrue((first.with_name('first.sqlite.feedback') / 'packets' / (pending+'.json')).is_file())
            m.publish(pending, self.lesson)
            self.assertEqual([r['id'] for r in m.retrieve(request)], [pending])
        with patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(second)):
            self.assertEqual(m.list_records(), [])
            self.assertEqual(m.retrieve(request), [])
            self.assertFalse(second.with_name('second.sqlite.feedback').exists())
            output = subprocess.check_output([sys.executable, m.__file__, 'retrieve', '--store', str(self.store),
                                              '--family', 'matrix', '--gallery-reference-id', 'CASE1'])
            self.assertEqual([r['id'] for r in json.loads(output)], [legacy])
        self.assertFalse(first.exists())
        self.assertFalse(second.exists())

    def test_consume_gallery_uses_explicit_gallery_profile_and_leaves_revision_pending(self):
        import personal_style
        gallery = Path(self.temp.name) / 'specific.sqlite'
        db = personal_style.connect(gallery)
        try:
            personal_style.record_gallery_event(db, 'revision',
                [dict(id='case', title='Case', family='freeform-ref', source='gallery')], 'Move the legend.')
            db.commit()
        finally:
            db.close()
        with patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.store / 'another.sqlite')):
            result = m.consume_gallery(gallery)
            self.assertEqual(result['processed'], 1)
            self.assertEqual(m.list_records(), [])
        records = m.list_records(gallery.with_name(gallery.name + '.feedback'))
        self.assertEqual([(r['id'], r['status']) for r in records], [(result['packets'][0], 'pending')])

    def test_windows_lock_releases_same_region_on_error(self):
        calls = []
        def lock(fd, mode, length):
            calls.append((mode, os.lseek(fd, 0, os.SEEK_CUR), length))
        api = SimpleNamespace(locking=lock, LK_LOCK=1, LK_UNLCK=0)
        with patch.object(m, 'WINDOWS', True), patch.dict(sys.modules, msvcrt=api):
            with self.assertRaisesRegex(ValueError, 'expected'):
                with m._lock(self.store):
                    raise ValueError('expected')
        self.assertEqual(calls, [(1, 0, 1), (0, 0, 1)])

    def test_new_feedback_uses_schema_family_identifiers(self):
        for family in ('heatmap', 'made-up-family'):
            with self.subTest(family=family), self.assertRaisesRegex(ValueError, 'figure_family'):
                self.queue(figure_family=family)
        with self.assertRaisesRegex(ValueError, 'figure_family'):
            self.queue(signal=None, figure_family=None)
        self.assertEqual(m.list_records(self.store), [])
        self.queue(figure_family='single-cell')
        self.assertEqual(m.list_records(self.store)[0]['status'], 'pending')

    def test_pending_never_retrieved(self):
        self.queue()
        self.assertEqual(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store), [])
        self.assertEqual(m.list_records(self.store)[0]['status'], 'pending')

    def test_template_exact_match(self):
        self.publish()
        for key in ('case_id', 'learned_method_id', 'reusable_case_id', 'pattern_id', 'gallery_reference_id'):
            self.assertEqual(len(m.retrieve(dict({key: 'CASE1'}, figure_family='matrix'), self.store)), 1)
        self.assertEqual(m.retrieve(dict(case_id='CASE12'), self.store), [])
        self.assertEqual(m.retrieve(dict(gallery_reference_id='CASE12', figure_family='matrix'), self.store), [])
        self.assertEqual(m.retrieve(dict(figure_family='CASE1'), self.store), [])

    def test_confirmed_family_preference_is_available_before_template_selection(self):
        intent = 'For heatmaps, prefer this annotation when there is a matching sample key.'
        scoped = self.queue(scope='global', user_instruction=intent, long_term_intent=intent, figure_family='matrix')
        m.publish(scoped, dict(self.lesson, user_acceptance=False,
                               acceptance_evidence=dict(quote=intent, source='test-message')), self.store)
        generic = self.queue(scope='global', user_instruction=intent, long_term_intent=intent,
                             figure_family=None)
        m.publish(generic, self.lesson, self.store)
        self.assertEqual([r['id'] for r in m.retrieve({'figure_family': 'matrix'}, self.store)], [scoped, generic])
        self.assertEqual([r['id'] for r in m.retrieve({'figure_family': 'tree'}, self.store)], [generic])
        self.assertEqual([r['id'] for r in m.retrieve({}, self.store)], [generic])

    def test_no_acceptance_cannot_activate(self):
        identifier = self.queue()
        with self.assertRaisesRegex(ValueError, 'user acceptance'):
            m.publish(identifier, dict(self.lesson, user_acceptance=False), self.store)
        self.assertEqual(m.list_records(self.store)[0]['status'], 'pending')

    def test_evidence_drift_rejected_on_publish(self):
        evidence = Path(self.temp.name) / 'final.pdf'
        evidence.write_bytes(b'original')
        identifier = self.queue(evidence=[dict(path=str(evidence), role='accepted-figure',
                                             sha256=hashlib.sha256(evidence.read_bytes()).hexdigest())])
        evidence.write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'SHA-256 mismatch'):
            m.publish(identifier, self.lesson, self.store)

    def test_packet_drift_rejected(self):
        identifier = self.queue()
        path = self.store / 'packets' / (identifier + '.json')
        record = json.loads(path.read_text())
        record['packet']['scope_key'] = 'OTHER'
        path.write_text(json.dumps(record))
        with self.assertRaisesRegex(ValueError, 'packet changed'):
            m.publish(identifier, self.lesson, self.store)

    def test_retire_keeps_history(self):
        identifier = self.publish()
        m.retire(identifier, 'User rejected this preference.', self.store)
        self.assertEqual(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store), [])
        record = json.loads((self.store / 'lessons' / (identifier + '.json')).read_text())
        self.assertEqual(record['lesson'], self.lesson)
        self.assertIn('User rejected', record['retirement_reason'])

    def test_store_isolation(self):
        self.publish()
        self.assertEqual(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), Path(self.temp.name) / 'other'), [])

    def test_store_environment_override_respects_explicit_store(self):
        other = self.store / 'other'
        with patch.dict(os.environ, {'BIOFIGURE_FEEDBACK_STORE': str(self.store)}):
            self.publish()
            self.assertEqual(len(m.retrieve(dict(case_id='CASE1', figure_family='matrix'))), 1)
            self.assertEqual(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), other), [])

    def test_concurrent_enqueue_no_lost_records(self):
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
            identifiers = list(pool.map(lambda _: self.queue(), range(30)))
        self.assertEqual(len(set(identifiers)), 30)
        self.assertEqual(len(m.list_records(self.store)), 30)

    def test_global_requires_quote_can_publish_without_render_acceptance(self):
        packet = dict(self.packet, scope='global', figure_family=None, user_instruction='Always omit AI footers.',
                      long_term_intent='Always omit AI footers.')
        identifier = m.enqueue(packet, self.store)['id']
        lesson = dict(self.lesson, user_acceptance=False,
                      acceptance_evidence=dict(quote=packet['long_term_intent'], source='test/message-1'))
        m.publish(identifier, lesson, self.store)
        self.assertEqual(len(m.retrieve({}, self.store)), 1)
        with self.assertRaisesRegex(ValueError, 'long_term_intent'):
            m.enqueue(dict(self.packet, scope='global'), self.store)

    def test_project_and_task_scope(self):
        self.publish(scope='task', scope_key='task1')
        self.assertEqual(len(m.retrieve(dict(task_id='task1', figure_family='matrix'), self.store)), 1)
        self.assertEqual(m.retrieve(dict(task_id='task2', figure_family='matrix'), self.store), [])
        self.publish(scope='project', scope_key=str(Path(self.temp.name)))
        self.assertEqual(len(m.retrieve(dict(project_root=str(Path(self.temp.name) / 'child' / '..'),
                                            figure_family='matrix'), self.store)), 1)
        self.assertEqual(m.retrieve(dict(project='relative/path'), self.store), [])

    def test_plain_text_only_and_immutable_publication(self):
        identifier = self.queue()
        with self.assertRaises(ValueError):
            m.publish(identifier, dict(self.lesson, command='execute'), self.store)
        with self.assertRaises(ValueError):
            m.publish(identifier, dict(self.lesson, summary='```python\npass\n```'), self.store)
        m.publish(identifier, self.lesson, self.store)
        with self.assertRaisesRegex(ValueError, 'already published'):
            m.publish(identifier, self.lesson, self.store)

    def test_reader_skips_corruption_and_does_not_hash_artifacts(self):
        self.publish()
        (self.store / 'lessons' / 'broken.json').write_text('{')
        with patch.object(m, '_sha', side_effect=AssertionError('foreground must not hash plot data')):
            self.assertEqual(len(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store)), 1)

    def test_enqueue_does_not_hash_large_artifacts(self):
        evidence = Path(self.temp.name) / 'data.csv'
        evidence.write_bytes(b'input')
        with patch.object(m, '_sha', side_effect=AssertionError('queue must not hash plot data')):
            identifier = self.queue(evidence=[dict(path=str(evidence), role='input', sha256='0' * 64)])
        with self.assertRaisesRegex(ValueError, 'SHA-256 mismatch'):
            m.publish(identifier, self.lesson, self.store)

    def test_latest_matching_lessons_first_and_include_evidence(self):
        first = self.publish()
        second = self.publish()
        results = m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store)
        self.assertEqual([item['id'] for item in results], [second, first])
        self.assertIn('published_at', results[0])
        self.assertEqual(results[0]['evidence'], [])

    def test_reader_limit(self):
        for _ in range(7):
            self.publish()
        self.assertEqual(len(m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store)), 5)

    def test_reader_survives_moved_evidence_files(self):
        evidence = Path(self.temp.name) / 'final.pdf'
        evidence.write_bytes(b'original')
        identifier = self.queue(evidence=[dict(path=str(evidence), role='accepted-figure',
                                             sha256=hashlib.sha256(evidence.read_bytes()).hexdigest())])
        m.publish(identifier, self.lesson, self.store)
        evidence.unlink()
        results = m.retrieve(dict(case_id='CASE1', figure_family='matrix'), self.store)
        self.assertEqual([item['id'] for item in results], [identifier])
        self.assertEqual(results[0]['evidence'][0]['path'], str(evidence))

    def test_avoid_lesson_publishes_on_the_user_quote_alone(self):
        instruction = '不要用外置标签轨'
        packet = dict(self.packet, scope='task', scope_key='task1', user_instruction=instruction,
                      correction=instruction, constraint='avoid', avoid_targets=['external-label-rail'])
        identifier = m.enqueue(packet, self.store)['id']
        lesson = dict(self.lesson, user_acceptance=False,
                      acceptance_evidence=dict(quote=instruction, source='test-conversation/message-7'))
        m.publish(identifier, lesson, self.store)
        found = m.retrieve(dict(task_id='task1', figure_family='matrix'), self.store)
        self.assertEqual([(row['constraint'], row['avoid_targets']) for row in found],
                         [('avoid', ['external-label-rail'])])
        self.assertEqual(m.list_records(self.store)[0]['constraint'], 'avoid')

    def test_avoid_lesson_cannot_invent_a_quote(self):
        instruction = '不要用外置标签轨'
        packet = dict(self.packet, scope='task', scope_key='task1', user_instruction=instruction,
                      correction=instruction, constraint='avoid')
        identifier = m.enqueue(packet, self.store)['id']
        with self.assertRaisesRegex(ValueError, 'quote the user instruction'):
            m.publish(identifier, dict(self.lesson, user_acceptance=False,
                                       acceptance_evidence=dict(quote='用户希望更简洁', source='test')), self.store)
        with self.assertRaisesRegex(ValueError, 'constraint'):
            m.enqueue(dict(self.packet, constraint='prefer'), self.store)
        with self.assertRaisesRegex(ValueError, 'avoid_targets'):
            m.enqueue(dict(self.packet, constraint='avoid', avoid_targets=['']), self.store)

    def test_acceptance_source_required(self):
        identifier = self.queue()
        with self.assertRaisesRegex(ValueError, 'acceptance_evidence'):
            m.publish(identifier, dict(self.lesson, acceptance_evidence={}), self.store)

    def test_accept_records_user_quote_and_publish_uses_it(self):
        identifier = self.queue()
        figure = Path(self.temp.name) / 'final.png'
        figure.write_bytes(b'accepted png')
        lesson = dict(self.lesson, acceptance_evidence=dict(quote='', source=''))
        record = m.accept(identifier, '可以，就这样', 'conversation/message-9', [figure], self.store)
        self.assertEqual(record['artifacts'], [dict(path=str(figure),
                                                   sha256=hashlib.sha256(figure.read_bytes()).hexdigest())])
        m.publish(identifier, lesson, self.store)
        published = json.loads((self.store / 'lessons' / (identifier + '.json')).read_text())
        self.assertEqual(published['lesson']['acceptance_evidence']['quote'], '可以，就这样')
        self.assertEqual(published['acceptance']['artifacts'][0]['path'], str(figure))
        self.assertEqual(m.list_records(self.store)[0]['accepted'], True)

    def test_accept_is_bound_to_one_packet(self):
        identifier = self.queue()
        with self.assertRaisesRegex(ValueError, 'invalid feedback id'):
            m.accept('nope', '可以', 'message', store=self.store)
        m.accept(identifier, '可以', 'message', store=self.store)
        with self.assertRaisesRegex(ValueError, 'already recorded'):
            m.accept(identifier, '可以', 'message', store=self.store)
        with self.assertRaisesRegex(ValueError, 'absolute'):
            m.accept(self.queue(), '可以', 'message', ['relative.png'], self.store)
        self.assertIsNone(m._acceptance(self.store, identifier, '0' * 64))

    def test_enqueue_requires_figure_family_outside_global(self):
        with self.assertRaisesRegex(ValueError, 'figure_family'):
            m.enqueue(dict(self.packet, figure_family=None), self.store)
        intent = 'Always omit AI footers.'
        m.enqueue(dict(self.packet, scope='global', figure_family=None,
                       user_instruction=intent, long_term_intent=intent), self.store)

    def test_five_slots_rotate_across_scopes(self):
        for _ in range(3):
            self.publish()
        for _ in range(3):
            self.publish(scope='task', scope_key='task1')
        results = m.retrieve(dict(case_id='CASE1', task_id='task1', figure_family='matrix'), self.store)
        self.assertEqual([item['scope'] for item in results], ['task', 'template'] * 2 + ['task'])

    def test_consume_gallery_keeps_stars_out_of_the_lesson_queue(self):
        import personal_style
        gallery = Path(self.temp.name) / 'personal.sqlite'
        db = personal_style.connect(gallery)
        reference = [dict(id='case', title='Case', family='matrix', source='gallery')]
        personal_style.record_gallery_event(db, 'star', reference)
        personal_style.record_gallery_event(db, 'unstar', reference)
        personal_style.record_gallery_event(db, 'revision', reference, 'Move the legend outside.')
        db.commit()
        db.close()
        first = m.consume_gallery(gallery, self.store)
        self.assertEqual((first['processed'], first['references'], first['cursor']), (1, 2, 3))
        packets = m.list_records(self.store)
        self.assertEqual([row['figure_family'] for row in packets], ['matrix'])
        second = m.consume_gallery(gallery, self.store)
        self.assertEqual((second['processed'], second['cursor'], second['more']), (0, 3, False))
        self.assertEqual(len(m.list_records(self.store)), 1)


if __name__ == '__main__':
    unittest.main()
