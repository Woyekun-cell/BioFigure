#!/usr/bin/env python3
"""Deterministic pre-code retrieval gate for cross-model BioFigure consistency.

Selection requests can opt into reading a declared comparison table. Preparation
does not render figures or infer scientific conclusions.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
import sys
import sqlite3
import uuid
from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from route_figure import load_metadata, route
from gallery_handoff import REUSE_ACTION
from plan_figure_method import compile_plan
from retrieve_reproduction import retrieve as retrieve_reproduction
from retrieve_scidraw import retrieve as retrieve_scidraw
from retrieve_capabilities import retrieve as retrieve_capabilities
from reuse_templates import retrieve as retrieve_templates
from retrieve_learned_methods import retrieve as retrieve_learned
from reference_modes import (resolve_request_mode, code_gate, ORIGINAL_MATERIAL,
                             PRIMARY_REPRODUCTION_MATERIAL, is_custom_original_pattern)

_ref_spec = importlib.util.spec_from_file_location('biofigure_references', ROOT / 'scripts/retrieve_references.py')
_ref_module = importlib.util.module_from_spec(_ref_spec)
assert _ref_spec and _ref_spec.loader
_ref_spec.loader.exec_module(_ref_module)
retrieve_top_journal = _ref_module.retrieve

DOMAIN_ALIASES = {
    'transcriptomics-metabolomics-multiomics': ['multi-omics', 'single-cell', 'matrix'],
    'single-cell-spatial': ['single-cell', 'matrix'],
    'chromatin-epigenome': ['chromatin', 'genomics'],
    'genome-sequence-variation': ['genomics', 'structural-variation', 'comparative-genomics'],
    'phylogeny-synteny-gene-family': ['comparative-genomics', 'genomics'],
    'imaging-assay': ['distribution', 'single-cell'],
    'machine-learning': ['genomics', 'single-cell'],
    'schematic-mechanism': ['multi-omics', 'genomics'],
    'multipanel': ['multi-omics', 'single-cell', 'matrix'],
}


def finalize_receipt(result: dict) -> dict:
    result.pop('feedback_lessons', None)
    result.pop('personal_style', None)
    request = result.get('request') or {}
    if ('request' in result and request.get('use_personal_style') is not False
            and request.get('reference_mode') != 'reproduction'
            and result.get('route', {}).get('reference_resolution') != 'specified-source'):
        from feedback_learning import retrieve as retrieve_feedback
        from personal_style import snapshot

        # These are read-only suggestions. The science and rendering gates are unchanged.
        context = dict(request)
        selected = result.get('selected_reference_candidates', {}).get('planner_selected')
        if selected:
            context['selected_method_case_id'] = selected
        try:
            lessons = retrieve_feedback(context)
            if lessons:
                result['feedback_lessons'] = {'status': 'READ', 'advisory_only': True, 'lessons': lessons}
                result['feedback_lessons']['avoid'] = [
                    dict(id=lesson['id'], targets=lesson.get('avoid_targets', []), summary=lesson['summary'])
                    for lesson in lessons if lesson.get('constraint') == 'avoid']
        except (OSError, ValueError) as error:
            result['feedback_lessons'] = {'status': 'UNAVAILABLE', 'advisory_only': True, 'lessons': [], 'reason': str(error)}
        try:
            taste = snapshot(request.get('figure_family'))
            if taste['defaults'] or taste['starred']:
                result['personal_style'] = dict(advisory_only=True, **taste)
        except (OSError, sqlite3.Error) as error:
            result['personal_style'] = {'status': 'UNAVAILABLE', 'advisory_only': True, 'reason': str(error)}
    request = result.get('request', {})
    if result.get('status') == 'PREFLIGHT_COMPLETE' and (
            'gallery_reference_id' in request or 'gallery_handoff' in request):
        from gallery_handoff import resolve
        result['gallery_selection'] = resolve(request)
        if request.get('gallery_handoff',{}).get('completed_binding'):
            rel = 'scripts/gallery_completed.py'
            result['source_hashes'][rel]=hashlib.sha256((ROOT/rel).read_bytes()).hexdigest()
        if result['gallery_selection'].get('visual_study'):
            rel = 'scripts/gallery_visual_learning.py'
            result['source_hashes'][rel] = hashlib.sha256((ROOT / rel).read_bytes()).hexdigest()
        result['source_hashes']['scripts/gallery_handoff.py'] = hashlib.sha256(
            (ROOT / 'scripts/gallery_handoff.py').read_bytes()).hexdigest()
    if result.get('status') == 'PREFLIGHT_COMPLETE' and 'transfer_comparison' in request:
        from transfer_comparison import resolve as resolve_comparison
        result['transfer_comparison'] = resolve_comparison(request['transfer_comparison'])
        for filename in ('transfer_comparison.py', 'profile_figure_data.py'):
            rel = 'scripts/' + filename
            result['source_hashes'][rel] = hashlib.sha256((ROOT / rel).read_bytes()).hexdigest()
    if result.get('status') == 'PREFLIGHT_COMPLETE' and 'palette_request' in request:
        from palette_select import choose
        spec = request['palette_request']
        if not isinstance(spec, dict) or not spec.get('kind') or 'preferences' in spec:
            raise ValueError('palette_request requires a kind and explicit color constraints')
        defaults = result.get('personal_style', {}).get('defaults', {}) if request.get('use_personal_style', True) else {}
        try:
            scope = request.get('figure_family') if request.get('use_personal_style', True) else None
            result['palette_decision'] = choose(**spec, preferences=defaults, family=scope)
        except TypeError as exc:
            raise ValueError(f'Invalid palette_request: {exc}') from exc
        for rel in ('scripts/palette_select.py', 'scripts/palette_check.py', 'scripts/color_history.py',
                    'scripts/style_intent.py', 'atlas/style-intent.json', 'palettes/palette-library.yaml',
                    'scripts/scientific_palette.py', 'palettes/scientific-scales.json'):
            result['source_hashes'][rel] = hashlib.sha256((ROOT / rel).read_bytes()).hexdigest()
    result.pop('preparation_id', None)
    result.pop('planning_id', None)
    result.pop('invocation_id', None)
    result['planning_id'] = hashlib.sha256(json.dumps(result, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
    result['invocation_id'] = uuid.uuid4().hex
    result['preparation_id'] = hashlib.sha256(json.dumps(result, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
    return result


def prepare_original(request: dict, routed: dict, request_id: str, query: str, mode_was_explicit: bool = False) -> dict:
    """Plan from packaged or explicit custom patterns after case discovery."""
    from plan_pangenome_figure import compile_pangenome_plan
    scientific_plan = compile_pangenome_plan(query, request.get('pangenome_context'))
    if scientific_plan is not None and (scientific_plan['planning_status'] == 'NEEDS_SPEC' or request['figure_family'] != scientific_plan['families'][0]):
        return finalize_receipt({'schema_version': 1, 'status': 'NEEDS_SPEC', 'reference_mode': 'original',
            'request': request, 'request_id': request_id, 'code_gate': 'BLOCKED',
            'selected_reference_candidates': {'planner_selected': None}, 'method_plan': scientific_plan,
            'required_next_steps': ['resolve scientific intent, mapped fields, units, missingness and chart-family conflicts before design']})
    index = load_metadata(ROOT / 'patterns/index.yaml')['patterns']
    pattern = request.get('pattern_id')
    custom = is_custom_original_pattern(pattern, 'original')
    candidates = [item for item in index if item['pattern_id'] == pattern] if pattern else [
        item for item in index if item.get('task') == request['figure_task']]
    if custom:
        candidates = [{'pattern_id': pattern}]
    if len(candidates) != 1:
        return finalize_receipt({'schema_version': 1, 'status': 'READY_FOR_CHART_SELECTION',
            'reference_mode': 'original', 'request': request, 'request_id': request_id,
            'code_gate': 'BLOCKED_UNTIL_CHART_SELECTION_AND_CP2',
            'selected_reference_candidates': {'planner_selected': None},
            'method_plan': {'planning_status': 'CHART_SELECTION_REQUIRED', 'selected_case': None},
            'candidate_patterns': [item['pattern_id'] for item in candidates],
            'required_next_steps': ['select a compatible packaged Pattern or an explicit CUSTOM- original pattern; unresolved or ambiguous patterns do not authorize formal rendering']})
    item = candidates[0]
    if custom:
        registry = load_metadata(ROOT / 'renderer-registry.yaml')['renderers']
        card = {'data_contract': {}, 'renderer_options': [name for name, renderer in registry.items()
                                                       if renderer.get('language') == request['backend']]}
        pattern_material = set()
    else:
        card_path = 'patterns/' + item['path']
        card = load_metadata(ROOT / card_path)
        pattern_material = {card_path}
    from design_discovery import discover, material_paths
    discovery = discover(request, query)
    material = set(ORIGINAL_MATERIAL) | set(routed['modules']) | pattern_material | material_paths(discovery)
    missing = sorted(name for name in material if not (ROOT / name).is_file())
    selected = 'PATTERN-' + item['pattern_id']
    plan = {'planning_status': 'ORIGINAL_DESIGN_CANDIDATE', 'ready_to_render': False,
            'selected_case': {'case_id': selected, 'source': 'custom-original' if custom else 'packaged-pattern', 'high_fidelity_eligible': False},
            'families': [request['figure_family']], 'data_contract': card.get('data_contract', {}),
            'renderer_options': card.get('renderer_options', []),
            'claim_policy': 'original design; no source fidelity, archive qualification or visual acceptance inferred'}
    return finalize_receipt({'schema_version': 1, 'reference_mode': 'original',
        'mode_resolution': 'explicit' if mode_was_explicit else 'ordinary-draw-default',
        'status': 'NEEDS_SPEC' if missing else 'PREFLIGHT_COMPLETE', 'request': request,
        'request_id': request_id, 'query': query, 'route': routed, 'method_plan': plan,
        'source_hashes': {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest() for name in sorted(material) if (ROOT / name).is_file()},
        'missing_material': missing,
        'selected_reference_candidates': {'planner_selected': selected, 'reproduction': [], 'scidraw': [], 'top_journal': [], 'capability_graph': []},
        'learned_methods': discovery['optional_archive_search'],
        'reusable_templates': discovery['locked_template_search'],
        'design_discovery': discovery,
        'retrievals': {'design_references': discovery['candidates']}, 'code_gate': 'BLOCKED' if missing else code_gate('original'),
        'pre_code_gate': routed['pre_code_gate'],
        'required_next_steps': ['validate experimental units, input fields, scales and statistical intent',
            (REUSE_ACTION if discovery.get('gallery_reference_id') else
             'inspect a matched case figure and its paired code; bind design_precedent before CP2, or explain each rejected public recipe and summarize why other candidates do not fit'),
            'record original panels, elements, spatial topology and all six design decisions',
            'validate the Design Spec with this receipt before formal rendering',
            'inspect actual final-size PNG/PDF with all scientific, typography, color, layout and design-quality gates'],
        'claim_boundary': 'Original-design planning only; no rendering, visual acceptance or source reproduction is certified.'})


def prepare(request: dict, *, fixture_replay_case_id: str | None = None) -> dict:
    if not isinstance(request, dict):
        raise ValueError('request must be a mapping')
    request = dict(request)
    if fixture_replay_case_id:
        request.setdefault('reusable_case_id', fixture_replay_case_id)
    mode_was_explicit = 'reference_mode' in request
    reference_mode = resolve_request_mode(request)
    request['reference_mode'] = reference_mode
    request_schema = load_metadata(ROOT / 'schemas/figure-request.schema.yaml')
    request.setdefault('deliverable', request_schema['deliverable_default'])
    missing = [key for key in request_schema['required'] if key not in request or request[key] is None]
    if missing:
        raise ValueError('request schema missing required fields: ' + ', '.join(missing))
    for key in ('figure_task',):
        if not isinstance(request.get(key), str) or not request[key].strip():
            raise ValueError(f'{key} must be a non-empty string')
    family_aliases = {'genome distribution': 'genome', 'genome-distribution': 'genome', 'heatmap': 'matrix',
                      'time_series': 'time-series', 'single_cell': 'single-cell'}
    if isinstance(request.get('figure_family', ''), str):
        request['figure_family'] = family_aliases.get(request.get('figure_family', '').strip().lower(), request.get('figure_family', '').strip().lower())
    else:
        raise ValueError('figure_family must be a string')
    if request['figure_family'] and request['figure_family'] not in request_schema['figure_family']:
        raise ValueError('figure_family must be an explicit supported value')
    for key in ('required_tools', 'required_permissions', 'available_tools', 'available_permissions'):
        if key in request and (not isinstance(request[key], list) or not all(isinstance(x, str) and x for x in request[key])):
            raise ValueError(f'{key} must be a list of strings')
    unavailable_tools = sorted(set(request.get('required_tools', [])) - set(request.get('available_tools', [])))
    unavailable_permissions = sorted(set(request.get('required_permissions', [])) - set(request.get('available_permissions', [])))
    if 'statistics_required' in request and type(request['statistics_required']) is not bool:
        raise ValueError('statistics_required must be boolean')
    normalized_request = {key: request.get(key) for key in (
        'figure_task', 'figure_family', 'data_shape', 'pattern_id', 'primary_source',
        'primary_domain', 'primary_role', 'backend', 'deliverable', 'operation', 'use_personal_style')}
    if 'statistics_required' in request:
        normalized_request['statistics_required'] = request['statistics_required']
    for key in ('secondary_domains', 'secondary_roles', 'reference_sources'):
        if key in request:
            normalized_request[key] = sorted(set(request[key]))
    for key in ('required_tools', 'available_tools', 'required_permissions', 'available_permissions',
                'declared_tools', 'declared_permissions'):
        if key in request:
            normalized_request[key] = sorted(set(request[key]))
    volatile_request_fields = {'model_label','model_name','working_directory','cwd','timestamp'}
    for key, value in request.items():
        if key not in normalized_request and key not in volatile_request_fields:
            normalized_request[key] = value
    request_id = hashlib.sha256(json.dumps(normalized_request, sort_keys=True, ensure_ascii=False).encode()).hexdigest()
    if unavailable_tools or unavailable_permissions:
        return finalize_receipt({'schema_version': 1, 'status': 'BLOCKED_CAPABILITY', 'request_id': request_id,
                'missing_tools': unavailable_tools, 'missing_permissions': unavailable_permissions,
                'code_gate': 'BLOCKED', 'claim_boundary': 'No renderer code is authorized.'})
    task = request.get('figure_task')
    if not isinstance(task, str) or not task.strip():
        raise ValueError('figure_task is required; do not guess a chart from a vague request')
    family = request.get('figure_family', '')
    shape = request.get('data_shape', '')
    if not isinstance(shape, str):
        raise ValueError('data_shape must be a string')
    pattern = request.get('pattern_id', '')
    query = ' '.join(str(x).strip() for x in (task, family, shape, pattern) if isinstance(x, str) and x.strip())
    routed = route(request)
    specified_source = routed.get('reference_resolution') == 'specified-source'
    selected_card = reference_mode == 'original' and request.get('gallery_reference_id')
    if (specified_source or selected_card) and (not str(shape).strip() or not family):
        return finalize_receipt({
            'schema_version': 1, 'status': 'NEEDS_SPEC', 'reference_mode': reference_mode,
            'request': normalized_request, 'request_id': request_id, 'route': routed,
            'selected_reference_candidates': {'planner_selected': None},
            'method_plan': {'planning_status': 'NEEDS_SPEC', 'selected_case': None},
            'code_gate': 'BLOCKED',
            'required_next_steps': ['inspect the specified panel to identify its figure family and input fields'
                                    if specified_source else
                                    'identify figure_family and data_shape from the selected card, script and current inputs'],
        })
    if not isinstance(shape, str) or not shape.strip():
        return finalize_receipt({'schema_version': 1, 'status': 'NEEDS_SPEC', 'request_id': request_id,
                'request': normalized_request, 'selected_reference_candidates': {'planner_selected': None},
                'method_plan': {'planning_status': 'NEEDS_SPEC', 'selected_case': None, 'missing': ['data_shape']},
                'code_gate': 'BLOCKED',
                'required_next_steps': ['resolve missing scientific/data fields; do not infer unknown measurements']})
    if not family or request.get('operation') == 'select':
        advice = {}
        if 'comparison_data' in request and not specified_source:
            from profile_figure_data import profile
            data = request['comparison_data']
            if not isinstance(data, dict) or not isinstance(data.get('table'), str):
                raise ValueError('comparison_data requires an absolute CSV/TSV table path')
            path = Path(data['table'])
            if not path.is_absolute() or not isinstance(data.get('value'), str) or not data['value']:
                raise ValueError('comparison_data requires an absolute table path and a declared measurement')
            for key in ('groups', 'missing_tokens'):
                fields = data.get(key, [])
                if not isinstance(fields, list) or not all(isinstance(field, str) for field in fields):
                    raise ValueError(f'comparison_data.{key} must be a list of strings')
            facts = profile(path, data.get('groups', []), data.get('unit'), data.get('missing_tokens', []),
                            value=data['value'], sampling=data.get('sampling'), time=data.get('time'))
            advice = {'chart_decision': facts['chart_decision'], 'comparison_source': facts['source']}
            decision = facts['chart_decision']
            if decision['gallery_query'] and not selected_card:
                from gallery_reference_cards import gallery_cards
                try:
                    advice['comparison_gallery'] = gallery_cards(
                        decision['gallery_query'], category=decision['gallery_type'], offline=True)
                except (OSError, ValueError, ImportError) as exc:
                    advice['comparison_gallery'] = {'status': 'unavailable', 'reason': str(exc)}
        if family:
            next_step = ('review the specified panel with the user' if specified_source else
                         'find suitable Gallery cards with biofigure find --cards and select the best fitting reference, '
                         'or ask when the user wants to choose or a material ambiguity remains')
        else:
            next_step = 'analyze the scientific question and data shape, then propose a preferred chart and alternatives'
        if selected_card:
            next_step = 'review the selected Gallery card against the current data; keep its ID for the draw request'
        elif advice:
            decision = advice['chart_decision']
            next_step = ('Search gallery cards for: ' + decision['gallery_query'] if decision['gallery_query']
                         else '; '.join(decision['rationale']))
        return finalize_receipt({'schema_version': 1, 'status': 'READY_FOR_CHART_SELECTION', 'request_id': request_id,
                 **advice,
                'request': normalized_request, 'route': routed, 'selected_reference_candidates': {'planner_selected': None},
                'method_plan': {'planning_status': 'CHART_SELECTION_REQUIRED', 'selected_case': None},
                'code_gate': 'BLOCKED_UNTIL_CHART_SELECTION_AND_CP2',
                'required_next_steps': [next_step, 'after selection, prepare the draw or reproduction request and validate CP2']})
    if reference_mode == 'original':
        return prepare_original(normalized_request, routed, request_id, query, mode_was_explicit)
    # All three searches see the same evidence. A subsequent prepare verifies it afresh.
    from benchmark_core import registry_results
    benchmark = None if specified_source else registry_results(ROOT)
    method_plan = compile_plan(query, request.get('primary_source'), request.get('pangenome_context'),
                               benchmark=benchmark)
    if method_plan.get('learning_contract') and family != method_plan['families'][0]:
        method_plan['planning_status'] = 'NEEDS_SPEC'
        method_plan['missing'] = ['figure_family conflicts with the pangenome scientific intent; expected '+method_plan['families'][0]]
    if specified_source:
        bound = PRIMARY_REPRODUCTION_MATERIAL | set(routed['modules'])
        hashes = {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest()
                  for name in sorted(bound) if (ROOT / name).is_file()}
        missing = sorted(bound - hashes.keys())
        ready = method_plan.get('planning_status') == 'SOURCE_CANDIDATE' and not missing
        return finalize_receipt({
            'schema_version': 1, 'reference_mode': reference_mode,
            'mode_resolution': 'explicit' if mode_was_explicit else 'source-intent-inferred',
            'status': ('PREFLIGHT_COMPLETE' if ready else
                       'NEEDS_SPEC' if method_plan.get('planning_status') == 'NEEDS_SPEC' else 'NEEDS_REFERENCE'),
            'request': normalized_request, 'request_id': request_id, 'query': query,
            'route': routed, 'method_plan': method_plan,
            'source_hashes': hashes, 'missing_material': missing,
            'retrievals': {},
            'selected_reference_candidates': {'planner_selected': (method_plan.get('selected_case') or {}).get('case_id')},
            'code_gate': code_gate(reference_mode) if ready else 'BLOCKED',
            'pre_code_gate': routed['pre_code_gate'],
            'required_next_steps': ([
                'inspect the supplied panel, author code and matching inputs directly; use available captions as needed',
                'bind a primary-source lock with the source files and exact panel scope',
                'validate the Design Spec and inspect the current render against the specified panel',
            ] if ready else ['resolve missing source or scientific requirements before rendering']),
            'claim_boundary': 'The specified source defines the target; source fidelity requires current evidence.',
        })
    reproduction = retrieve_reproduction(query, limit=5, benchmark=benchmark)
    scidraw = retrieve_scidraw(query, limit=5)
    capability = retrieve_capabilities(query, limit=8, benchmark=benchmark)
    reusable_templates = retrieve_templates(normalized_request)
    learned_methods = retrieve_learned(query, case_id=request.get('learned_method_id'))
    if request.get('learned_method_id'):
        from retrieve_learned_methods import plan_from_learned
        method_plan = plan_from_learned(learned_methods['results'][0], query, family, method_plan)
    if fixture_replay_case_id:
        reusable_templates['mode'] = 'fixed_fixture_replay'
        reusable_templates['fixture_case_id'] = fixture_replay_case_id
    top_refs = []
    for domain in DOMAIN_ALIASES.get(request['primary_domain'], []):
        result = retrieve_top_journal(domain, task, pattern or None, 3)
        top_refs.extend(result['references'])
    seen = set()
    top_refs = [x for x in top_refs if not (x['atlas_id'] in seen or seen.add(x['atlas_id']))]
    registry_status = {
        'PASS': sum(bool(x.get('benchmark_eligible')) for x in reproduction['results']),
        'method_only_or_pending': sum(not bool(x.get('benchmark_eligible')) for x in reproduction['results']),
        'scope': 'only retrieved reproduction candidates; not the full benchmark registry',
    }
    reference_candidates = {
        'reproduction': [x['case_id'] for x in reproduction['results']],
        'scidraw': [x['case_id'] for x in scidraw['results']],
        'top_journal': [x['atlas_id'] for x in top_refs],
        'capability_graph': [x['case_id'] for x in capability['results']],
        'planner_selected': (method_plan.get('selected_case') or {}).get('case_id'),
    }
    bound_material = {
        'SKILL.md', 'manifest.yaml', 'static/core/execution-contract.yaml', 'schemas/figure-request.schema.yaml', 'schemas/figure-design-spec.schema.yaml',
        'checkpoints/checkpoints.yaml', 'scripts/prepare_figure.py', 'scripts/route_figure.py',
        'scripts/plan_figure_method.py', 'scripts/retrieve_reproduction.py', 'scripts/retrieve_scidraw.py',
        'scripts/retrieve_capabilities.py', 'scripts/retrieve_references.py', 'scripts/benchmark_core.py',
        'scripts/validate_design_spec.py', 'scripts/validate_checkpoints.py',
        'atlas/reproduction-derived-corpus.json', 'atlas/reproduction-methods.json',
        'atlas/scidraw-derived-corpus.json', 'atlas/scidraw-visual-grammar.yaml',
        'atlas/scidraw-source-compared-methods.json', 'atlas/scidraw-review-evidence.json',
        'atlas/scidraw-batch2-methods.json', 'atlas/scidraw-batch2-review-evidence.json',
        'atlas/scidraw-learning-ten-20260925.json', 'atlas/scidraw-learning-ten-20260925-02.json',
        'atlas/top-journal-corpus.yaml', 'atlas/unified-capability-graph.json',
        'atlas/family-execution-contracts.yaml', 'atlas/index.yaml', 'patterns/index.yaml',
        'renderer-registry.yaml', 'benchmark/registry.json',
        'scripts/plan_pangenome_figure.py',
        'atlas/reusable-template-index.json', 'scripts/reuse_templates.py',
        'scripts/run_template_replay.py', 'references/stable-template-reuse.md',
        'atlas/learned-method-index.json', 'scripts/retrieve_learned_methods.py',
        'scripts/build_learned_method_index.py', 'scripts/learning_materials.py',
        'scripts/figure_reference_search.py',
        'scripts/figure_library_categories.py',
        'scripts/reference_modes.py', 'scripts/reference_paths.py',
        'references/all-learning-transfer.md', 'references/all-learning-audit-defects.md',
        'atlas/learned-method-validations.json', 'scripts/validate_learned_reuse.py',
        'atlas/source-syntax-audit.json',
        *[rel for entry in learned_methods['results'] if entry['method_id'] == request.get('learned_method_id')
          for rel in entry['mandatory_read_set'] if '..' not in Path(rel).parts],
        *routed['modules'],
    }
    source_hashes = {name: hashlib.sha256((ROOT/name).read_bytes()).hexdigest()
                     for name in sorted(bound_material) if (ROOT/name).is_file()}
    missing_material = sorted(name for name in bound_material if not (ROOT/name).is_file())
    preflight_complete = method_plan.get('planning_status') in {'METHOD_CANDIDATE', 'SOURCE_CANDIDATE'} and bool(query) and not missing_material
    result = {
        'schema_version': 1,
        'reference_mode': reference_mode,
        'mode_resolution': 'explicit' if mode_was_explicit else 'source-intent-inferred',
        'status': 'PREFLIGHT_COMPLETE' if preflight_complete else 'NEEDS_REFERENCE',
        'request': normalized_request,
        'query': query,
        'request_id': request_id,
        'capabilities': {'required_tools': sorted(request.get('required_tools', [])),
                         'available_tools': sorted(request.get('available_tools', [])),
                         'required_permissions': sorted(request.get('required_permissions', [])),
                         'available_permissions': sorted(request.get('available_permissions', []))},
        'route': routed,
        'method_plan': method_plan,
        'source_hashes': source_hashes,
        'missing_material': missing_material,
        'retrievals': {
            'reproduction': reproduction,
            'scidraw': scidraw,
            'capability_benchmark': capability,
            'top_journal': {'references': top_refs, 'evidence_gap': not bool(top_refs),
                            'boundary': 'Only the returned reviewed figure records; no journal-name style inference.'},
        },
        'selected_reference_candidates': reference_candidates,
        'benchmark_summary': registry_status,
        'reusable_templates': reusable_templates,
        'learned_methods': learned_methods,
        'code_gate': 'BLOCKED_UNTIL_REFERENCE_ANALYSIS_AND_CP2',
        'pre_code_gate': routed['pre_code_gate'],
        'required_next_steps': [
            'open the selected source figure(s) and inspect the original-size image',
            'read the cited method/layout notes and source code when available',
            'record panels, elements, mappings, coordinates, alignment and reading order in reference_analysis',
            'compare candidate patterns and record adopted and rejected elements in the Design Spec',
            'run validate_design_spec.py; only then start writing renderer code',
            'if a locked template matches, run run_template_replay.py for this preparation and bind template_reuse; new data still needs fresh final-size review',
            'read every relevant learned method contract/source and bind adopted/rejected candidates, input adaptation and prior defects in learned_method_reuse',
        ],
        'claim_boundary': 'A retrieval hit is a candidate, not proof of visual mastery. Benchmark PASS, source fidelity, and user approval remain separate states.',
    }
    if method_plan.get('planning_status') == 'NEEDS_SPEC':
        result['status'] = 'NEEDS_SPEC'
        result['code_gate'] = 'BLOCKED'
        result['required_next_steps'] = ['resolve missing scientific/data fields; do not infer unknown measurements']
    return finalize_receipt(result)


def main() -> int:
    parser = argparse.ArgumentParser(description='Prepare one chart task by searching BioFigure references and benchmark evidence before coding.')
    parser.add_argument('request', type=Path, help='YAML request with figure_task, domain, role, backend, deliverable')
    parser.add_argument('--output', type=Path, required=True, help='write the preparation receipt JSON')
    args = parser.parse_args()
    try:
        raw = args.request.read_text(encoding='utf-8')
        request = yaml.safe_load(raw)
        result = prepare(request)
    except Exception as exc:
        raw = locals().get('raw', '')
        request_id = hashlib.sha256(raw.encode()).hexdigest()
        result = finalize_receipt({'schema_version': 1, 'status': 'INVALID_REQUEST',
                                   'request_id': request_id, 'code_gate': 'BLOCKED',
                                   'errors': [f'{type(exc).__name__}: {exc}'],
                                   'claim_boundary': 'No renderer code is authorized.'})
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    method_plan = result.get('method_plan')
    summary = {
        'status': result.get('status', 'INVALID_REQUEST'),
        'preparation_id': result.get('preparation_id'),
        'method_plan': method_plan.get('planning_status') if isinstance(method_plan, dict) else None,
        'code_gate': result.get('code_gate', 'BLOCKED'),
        'output': str(args.output),
    }
    if summary['status'] == 'PREFLIGHT_COMPLETE':
        summary['required_formats'] = result['route']['required_formats']
        summary['legend_default'] = 'Use a separate compact legend. Start labels near 88% of tick size at the readable floor, titles regular and no larger than ticks. Keep data-scaled keys faithful. Record legend_text and legend_title in pt and inspect the whole group, including colorbars and manual guides. See references/layout-spacing.md.'
        summary['readout_default'] = 'Show both axes, ticks, variable names and applicable units on Cartesian plots. Encode comparisons visually, including side panels. Keep exact values in data files. Respect shared axes and exact replays.'
        summary['outline_default'] = 'Check each layer in every panel, inset, marginal plot and annotation track. Choose fine edges from the actual palette and background, matching legend glyphs. Use subtler heatmap cell outlines. Choose only black, gray or off-white for decorative edges and review contrast. Preserve semantic edges, dense views and exact replays. See references/mark-opacity.md.'
    if result.get('gallery_selection'):
        summary['gallery_reference_id'] = result['gallery_selection']['gallery_id']
        if result.get('design_discovery', {}).get('gallery_reference_id'):
            summary['gallery_action'] = REUSE_ACTION
    if summary['status'] != 'PREFLIGHT_COMPLETE':
        for key in ('errors', 'missing_material', 'missing_tools', 'missing_permissions', 'required_next_steps'):
            if result.get(key):
                summary[key] = result[key]
        if summary['status'] == 'NEEDS_SPEC' and isinstance(method_plan, dict) and method_plan.get('missing'):
            summary['missing_requirements'] = method_plan['missing']
    print(json.dumps(summary, ensure_ascii=False))
    return 0 if result['status'] == 'PREFLIGHT_COMPLETE' else 2


if __name__ == '__main__':
    raise SystemExit(main())
