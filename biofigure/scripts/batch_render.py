"""Run independent BioFigure jobs in new directories, retaining per-figure checks."""
from concurrent.futures import ThreadPoolExecutor
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent


def load_jobs(path, retry, trusted=False):
    data = json.loads(path.read_text(encoding='utf-8'))
    if retry:
        if not isinstance(data, dict) or not isinstance(data.get('results'), list):
            raise ValueError('Expected a previous batch.json')
        data = [r['job'] for r in data['results'] if r['status'] == 'FAILED']
    if not isinstance(data, list) or not data:
        raise ValueError('Expected a non-empty list of jobs')
    seen = set()
    for j in data:
        if not isinstance(j, dict):
            raise ValueError('Every job must be an object')
        ident = j['id']
        if not isinstance(ident, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,79}', ident) or ident.lower() in seen:
            raise ValueError(f'Invalid or duplicate job ID: {ident}')
        seen.add(ident.lower())
        if 'script' in j:
            if not trusted:
                raise ValueError('Only use --trusted-benchmark for reviewed local R scripts')
            if set(j) != {'id','contract','script','inputs'} or not isinstance(j['inputs'],dict):
                raise ValueError('Benchmark jobs need id, contract, script and inputs')
            for k in ('contract','script'):
                j[k] = str((path.parent / j[k]).resolve())
            for target, source in j['inputs'].items():
                if not target or Path(target).is_absolute() or '..' in Path(target).parts or '=' in str(source):
                    raise ValueError('Invalid benchmark file mapping')
                j['inputs'][target] = str((path.parent / source).resolve())
            continue
        if ('gallery_id' in j) == ('case' in j):
            raise ValueError('Specify exactly one of case or gallery_id')
        allowed = {'id','gallery_id'} if 'gallery_id' in j else {'id','case','formats'}
        if 'case' in j and 'input' in j:
            allowed.update(('input','experimental_unit','independence','value_unit'))
            if not isinstance(j['input'], str) or not j['input'].strip():
                raise ValueError('Expected an input path')
            j['input'] = str((path.parent / j['input']).resolve())
        if set(j) - allowed or not all(isinstance(v, str) and v.strip() and not v.startswith('-')
                                        for k,v in j.items() if k != 'formats'):
            raise ValueError(f'Unknown or invalid fields for {ident}')
        if 'formats' in j and j['formats'] not in (['png'], ['pdf','png'], ['png','pdf']):
            raise ValueError('formats must include png and optionally pdf')
    return data


def command(j, cwd):
    out = str(cwd / 'output')
    if 'script' in j:
        args = [str(HERE/'run_benchmark_case.py'), '--contract', j['contract'],
                '--script', j['script'], '--output', out]
        for target, source in j['inputs'].items():
            args.extend(['--input', f'{source}={target}'])
        return args
    if 'gallery_id' in j:
        return [str(HERE/'replay_gallery_reference.py'), j['gallery_id'], '--output', out]
    args = [str(HERE/'run_public_example.py'), j['case'], '--output-dir', out]
    for key in ('input','experimental_unit','independence','value_unit'):
        if key in j:
            args.extend(['--'+key.replace('_','-'), j[key]])
    return args + ['--formats', *j.get('formats',['pdf','png'])]


def dispatch(plan, root, engine, env):
    if engine == 'mirai':
        path, results = root/'plan.json', root/'exit.json'
        path.write_text(json.dumps(plan), encoding='utf-8')
        with (root/'scheduler.log').open('wb') as log:
            proc = subprocess.run(['Rscript','--vanilla',str(HERE/'batch_render.R'),str(path),
                                   str(results)], cwd=root, env=env, stdout=log, stderr=subprocess.STDOUT)
        if proc.returncode:
            raise RuntimeError(f'mirai failed; inspect {root / "scheduler.log"}')
        return json.loads(results.read_text(encoding='utf-8'))

    def run(job):
        cwd = Path(job['cwd'])
        with (cwd/'stdout.log').open('wb') as out, (cwd/'stderr.log').open('wb') as err:
            proc = subprocess.run([sys.executable,*job['argv']],cwd=cwd,env=env,stdout=out,stderr=err)
        return {'code':proc.returncode}

    with ThreadPoolExecutor(max_workers=plan['workers']) as pool:
        return list(pool.map(run,plan['jobs']))


def main():
    parser = argparse.ArgumentParser(description=__doc__,epilog='See references/batch.md for the JSON job format.')
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--manifest', type=Path, help='JSON list of independent jobs')
    source.add_argument('--retry-failed', type=Path, help='previous batch.json; use a fresh output directory')
    parser.add_argument('--output',type=Path, required=True,help='new output directory')
    parser.add_argument('--workers',type=int,default=2,help='maximum local concurrency (default 2)')
    parser.add_argument('--engine',choices=['auto','serial','process','mirai'],default='auto')
    parser.add_argument('--trusted-benchmark',action='store_true',
                        help='Allow reviewed local benchmark scripts (executes R code)')
    args = parser.parse_args()
    try:
        jobs = load_jobs((args.manifest or args.retry_failed).resolve(), bool(args.retry_failed), args.trusted_benchmark)
        if args.workers < 1:
            raise ValueError('workers must be positive')
        workers = min(len(jobs),args.workers,os.cpu_count() or 1)
        engine = args.engine
        if args.engine == 'auto' and any(j.get('case') == 'dense-heatmap' for j in jobs):
            workers = 1
        if engine == 'auto':
            engine = 'serial' if workers == 1 else 'process'
        if engine == 'serial':
            workers = 1
        root = args.output.resolve()
        root.mkdir(parents=True,exist_ok=False)
        env = dict(os.environ, OMP_NUM_THREADS='1', OPENBLAS_NUM_THREADS='1',
                   MKL_NUM_THREADS='1', VECLIB_MAXIMUM_THREADS='1')
        plan = dict(workers=workers, python=sys.executable, jobs=[],
                    library_root=str(HERE.parents[1]/'work'/'biofigure-r'))
        for j in jobs:
            cwd = root / j['id']
            cwd.mkdir()
            plan['jobs'].append(dict(cwd=str(cwd),argv=command(j,cwd)))
        start = time.monotonic()
        exits = dispatch(plan,root,engine,env)
        if len(exits) != len(jobs):
            raise ValueError('Incomplete scheduler results')
        results = []
        for j, exit_info in zip(jobs,exits):
            status = 'FAILED' if exit_info['code'] else 'RENDERED_PENDING_VISUAL_REVIEW'
            if 'script' in j and not exit_info['code']:
                receipt = root / j['id'] / 'output' / 'receipt.json'
                artifacts = json.loads(receipt.read_text(encoding='utf-8'))['artifacts'] if receipt.is_file() else []
                rendered = any(Path(a['path']).suffix.lower() in {'.png','.pdf','.svg','.tiff','.tif','.jpg','.jpeg'}
                               for a in artifacts)
                status = 'BENCHMARK_RAN_PENDING_AUDIT' if rendered else 'FAILED'
                if not rendered:
                    exit_info['error'] = 'No figure recorded under results/'
            results.append(dict(job=j,status=status,**exit_info))
        failed = sum(row['status']=='FAILED' for row in results)
        report = dict(engine=engine,workers=workers,elapsed_seconds=round(time.monotonic()-start,3),
                      failed=failed,total=len(jobs))
        (root/'batch.json').write_text(json.dumps(dict(report,results=results),indent=2,ensure_ascii=False),encoding='utf-8')
        print(json.dumps(dict(report,report=str(root/'batch.json')),ensure_ascii=False))
        return int(bool(failed))
    except (OSError,ValueError,KeyError,TypeError,RuntimeError) as exc:
        parser.error(str(exc))


if __name__ == '__main__':
    sys.exit(main())
