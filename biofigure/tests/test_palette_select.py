"""Behavior of selection, project-scoped locks and optional palette diagnostics."""
from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import palette_select as palette
from palette_check import evaluate
import personal_style


def groups(**kwargs):
    kwargs.setdefault('levels', ['Control', 'Treatment'])
    return palette.choose(kind='categorical', **kwargs)


class PaletteSelectionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        self.profile = self.directory / 'profile.sqlite'
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.profile), BIOFIGURE_UPDATE_CHECK='off')
        env.start()
        self.addCleanup(env.stop)

    def project(self):
        path = self.directory / 'project-style.yaml'
        mapping = {'Control': '#E69F00', 'Old': '#56B4E9'}
        path.write_text(yaml.safe_dump({'palette': {'color_by': 'group',
            'palette_id': 'okabe-ito-8', 'mapping': mapping}}), encoding='utf-8')
        return path

    def test_bilingual_tone_range_legend_and_stack(self):
        for brief in ('不要太鲜艳，多色相，堆叠柱无描边，图例放上面',
                      'Muted multi-hue bars, no outline, legend at the top'):
            with self.subTest(brief=brief):
                result = groups(request=brief, mark='stack', diagnose=False)
                self.assertEqual(result['explicit'], {'palette_tone': 'muted', 'hue_range': 'multi',
                                                      'legend_position': 'top', 'stack_outline': 'none'})
                self.assertEqual(result['stack_outline'], 'none')
                self.assertTrue(result['advisory_only'])

    def test_negations_do_not_vote_for_the_unwanted_color(self):
        for text in ('not vivid', 'not too vivid', '不要太鲜艳'):
            with self.subTest(text=text):
                self.assertNotEqual(palette.intent(text).get('palette_tone'), 'vivid')
        for text in ('不要红、蓝和绿色', 'Avoid red, blue and green', 'Do not use red, blue and green'):
            with self.subTest(text=text):
                result = groups(request=text, diagnose=False)
                self.assertEqual(result['filters']['avoid'], ['blue', 'green', 'red'])

    def test_label_hues_and_negated_palette(self):
        for brief in ('Control用红色，Treatment用蓝色', 'Control is red, Treatment is blue'):
            with self.subTest(brief=brief):
                self.assertEqual(groups(request=brief, diagnose=False)['requested_hues'],
                                 {'Control': 'red', 'Treatment': 'blue'})
        result = groups(request='不要莫兰迪，用马卡龙', diagnose=False)
        self.assertEqual(result['palette_id'], 'biofigure-macaron-8')
        self.assertIn('biofigure-morandi-8', result['filters']['exclude'])

    def test_project_reorders_by_label_and_keeps_absent_categories_reserved(self):
        path = self.project()
        original = path.read_bytes()
        result = groups(levels=['Treatment', 'Control'], project_style=path, color_by='group')
        self.assertEqual(result['mapping']['Control'], '#E69F00')
        self.assertNotIn('#56B4E9', result['mapping'].values())
        self.assertEqual(result['palette_id'], 'okabe-ito-8')
        changed = groups(project_style=path, request='Control=#338899', color_by='group')
        self.assertEqual(changed['mapping']['Control'], '#338899')
        self.assertTrue(any('Control' in warning for warning in changed['warnings']))
        self.assertEqual(path.read_bytes(), original)
        with self.assertRaises(ValueError):
            groups(project_style=path, color_by='organ')

    def test_no_silent_reassignment_of_reserved_or_explicit_locks(self):
        with self.assertRaises(ValueError):
            groups(locked={'Control': '#004488'}, request='Control=#FFFFFF')
        with self.assertRaises(ValueError):
            groups(project_style=self.project(), color_by='group', locked={'Treatment': '#56B4E9'})

    def test_prior_feedback_does_not_override_current_locks(self):
        result = groups(locked={'Control': '#004488'}, preferences={'hue_range': 'warm'})
        self.assertEqual(result['mapping']['Control'], '#004488')
        result = groups(project_style=self.project(), color_by='group', preferences={'hue_range': 'cool'})
        self.assertEqual(result['mapping']['Control'], '#E69F00')

    def test_family_defaults_and_explicit_override_via_external_cli(self):
        with closing(personal_style.connect(self.profile)) as db:
            for n in range(3):
                personal_style.observe_many(db, 'composition', f'figure-{n}',
                    {'palette_tone': 'vivid', 'hue_range': 'cool', 'stack_outline': 'outer'})
        before = self.profile.read_bytes()
        def query(*args):
            raw = subprocess.check_output([sys.executable, str(ROOT / 'bin/biofigure'), 'palette',
                '--kind', 'categorical', '--levels', 'Control', 'Treatment', '--mark', 'stack', *args],
                cwd=self.directory)
            return json.loads(raw)
        learned = query('--family', 'composition')
        self.assertEqual(learned['filters']['tone'], 'vivid')
        self.assertEqual(learned['stack_outline'], 'outer')
        overridden = query('--family', 'composition', '--request', '低饱和，多色相，不要描边')
        self.assertEqual(overridden['filters']['tone'], 'muted')
        self.assertEqual(overridden['filters']['hues'], 'multi')
        self.assertEqual(overridden['stack_outline'], 'none')
        self.assertNotIn('palette_tone', overridden['preferences_used'])
        self.assertEqual(query('--family', 'genome')['preferences_used'], {})
        self.assertEqual(before, self.profile.read_bytes())

    def test_categorical_inputs_cannot_overflow_or_mix_scale_types(self):
        for kwargs in (dict(levels=['A','A']), dict(levels=['', 'B']), dict(levels=list('ABCDEFGHIJK')),
                       dict(locked={'Missing': '#8844FF'}), dict(locked={'Control': '#123', 'Treatment': '#1177FF'}),
                       dict(request='Control=#112233, Treatment=#112233'), dict(palette_id='viridis-10'),
                       dict(limits=[0,1]), dict(center=0), dict(alpha=0), dict(alpha=float('nan'))):
            with self.subTest(kwargs=kwargs), self.assertRaises(ValueError):
                groups(**kwargs)

    def test_transparency_and_background_affect_displayed_distances_only(self):
        mapping = {'Control': '#000000', 'Treatment': '#FF0000'}
        base = groups(mark='line', locked=mapping)
        light = groups(mark='line', locked=mapping, alpha=.5)
        dark = groups(mark='line', locked=mapping, alpha=.5, background='#000000')
        self.assertEqual([r['contrast_min'] for r in (base, light, dark)], [4.0, 2.43, 1.0])
        self.assertEqual(light['mapping'], mapping)
        self.assertTrue(any('透明度' in text for text in light['warnings']))
        try:
            displayed = evaluate(['#808080', '#FF8080'])
        except ImportError:
            self.assertNotIn('CAM02_UCS', light)
            self.assertTrue(any('色觉' in text for text in light['warnings']))
            return
        for name, view in displayed['views'].items():
            self.assertEqual(light['CAM02_UCS'][name]['distance'], round(view['closest_pair']['distance'], 2))
            self.assertEqual(light['CAM02_UCS'][name]['labels'], list(mapping))

    def test_cvd_results_cover_the_winning_mapping(self):
        result = groups(request='Colorblind friendly，检查色盲', levels=['A','B','C','D'])
        try:
            raw = evaluate(result['mapping'].values())
        except ImportError:
            self.assertNotIn('cvd_min', result)
            self.assertTrue(any('色觉' in text for text in result['warnings']))
            return
        for name, view in raw['views'].items():
            pair = view['closest_pair']
            labels = [result['levels'][i] for i in pair['indices_zero_based']]
            self.assertEqual(result['CAM02_UCS'][name]['labels'], labels)
        self.assertEqual(result['cvd_min'], min(r['distance'] for name,r in result['CAM02_UCS'].items()
                                                if name.endswith('_100')))

    def test_dependency_failure_cannot_be_reported_as_a_cvd_pass(self):
        with patch.dict(sys.modules, {'colorspacious': None}):
            result = groups(request='检查色盲')
        self.assertNotIn('cvd_min', result)
        self.assertNotIn('CAM02_UCS', result)
        self.assertTrue(any('色觉' in text for text in result['warnings']))
        with self.assertRaises(ValueError):
            groups(request='colorblind', diagnose=False)

    def test_explicit_gradient_cvd_request_cannot_disappear(self):
        result = palette.choose(kind='sequential', limits=[0,1], request='检查色盲')
        self.assertTrue('CAM02_UCS' in result or any('色觉' in w or '色盲' in w for w in result['warnings']))

    def test_full_luts_center_and_reverse(self):
        sequential = palette.choose(kind='sequential', limits=[0,1], palette_id='biofigure-aqua-blue')
        self.assertEqual(sequential['n_colors'], 256)
        self.assertEqual(sequential['library_sha256'], hashlib.sha256(palette.LIB.read_bytes()).hexdigest())
        settings = dict(kind='diverging', palette_id='biofigure-blue-coral', limits=[-2,5], center=0)
        original = palette.choose(**settings)
        reversed_scale = palette.choose(**settings, request='reverse')
        self.assertEqual(len(original['stops']), 257)
        self.assertEqual(original['stops'][128], '#F9F9F9')
        self.assertEqual(original['stops'][::-1], reversed_scale['stops'])
        self.assertEqual(reversed_scale['center'], 0)
        fixed = palette.choose(kind='diverging', limits=[-2,5], center=0, request='蓝白红，不要反转')
        self.assertEqual(fixed['direction'], 1)

    def test_invalid_gradient_contract_and_tampered_lookup_table(self):
        for opts in (dict(kind='diverging', limits=[-2,7]), dict(kind='diverging', limits=[0,1],center=1),
                     dict(kind='sequential',limits=[0,1],center=0), dict(kind='sequential',limits=[2,1]),
                     dict(kind='sequential',limits=[0,float('inf')]), dict(kind='sequential',levels=['A'])):
            with self.subTest(opts=opts), self.assertRaises(ValueError):
                palette.choose(**opts)
        bad = self.directory / 'palettes/contrast-luts.csv'
        bad.parent.mkdir()
        bad.write_text('changed', encoding='utf-8')
        with patch.object(palette, 'ROOT', self.directory), self.assertRaisesRegex(ValueError, '校验'):
            palette.choose(kind='sequential', palette_id='biofigure-aqua-blue', limits=[0,1])

    def test_fixed_order_five_color_palette(self):
        key = 'cpnet-4712-5'
        source = next(p for p in yaml.safe_load(palette.LIB.read_bytes())['palettes'] if p['id'] == key)
        result = groups(levels=list('ABCDE'), palette_id=key)
        self.assertEqual(list(result['mapping'].values()), source['colors'])
        self.assertTrue(any('CC BY-NC-ND' in text for text in result['warnings']))
        with self.assertRaises(ValueError):
            groups(levels=list('ABCD'), palette_id=key)

    def test_every_registered_palette_is_selectable_by_exact_id(self):
        library = yaml.safe_load(palette.LIB.read_bytes())
        for item in library['palettes']:
            with self.subTest(palette_id=item['id']):
                options = {'levels': list('ABCDE')} if item['kind'] == 'categorical' else {'limits': [-2,5]}
                if item['kind'] == 'diverging':
                    options['center'] = 0
                selected = palette.choose(kind=item['kind'], request=item['id'], diagnose=False, **options)
                self.assertEqual(selected['palette_id'], item['id'])
                if item.get('lookup_table'):
                    self.assertEqual(selected['n_colors'], item['lookup_table']['rows'])
                if item['id'].startswith('cpnet-'):
                    self.assertEqual(list(selected['mapping'].values()), item['colors'])
