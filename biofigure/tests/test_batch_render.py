import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
from batch_render import load_jobs


class BatchTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix='bf batch ')
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.manifest = self.base/'jobs.json'

    def write(self, jobs):
        self.manifest.write_text(json.dumps(jobs), encoding='utf-8')

    def test_reject_bad_jobs_before_launch(self):
        for jobs in ([], [{'id':'../escape','case':'heatmap'}],
                     [{'id':'a','case':'bubble'}, {'id':'A','case':'heatmap'}],
                     [{'id':'a','case':'heatmap','gallery_id':'x'}],
                     [{'id':'a','case':'bubble','args':'extra'}],
                     [{'id':'a','script':'render.R','contract':'c.json','inputs':{}}]):
            self.write(jobs)
            with self.assertRaises(ValueError):
                load_jobs(self.manifest, False)

    def test_relative_input(self):
        self.write([dict(id='a',case='boxplot',input='d.csv')])
        self.assertEqual(load_jobs(self.manifest,False)[0]['input'],str((self.base/'d.csv').resolve()))

    def cli(self, *args):
        return subprocess.run([sys.executable,str(ROOT/'bin/biofigure'),'batch',*args],
                              cwd=self.base, env=dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.base/'db')),
                              text=True,capture_output=True,timeout=60)

    @unittest.skipUnless(shutil.which('Rscript'), 'requires R')
    def test_isolation_and_retry(self):
        (self.base/'c.json').write_text('{"case_id":"test"}')
        (self.base/'plot.R').write_text('dir.create("results")\npdf("results/test.pdf")\nplot(1:3)\ndev.off()\n')
        self.write([dict(id=k,contract='c.json',script='plot.R',inputs={'data.csv': k+'.csv'})
                    for k in ['ok','missing']])
        (self.base/'ok.csv').write_text('x\n1\n')
        args = ['--trusted-benchmark','--manifest','jobs.json','--output','first']
        run = self.cli(*args)
        self.assertEqual(run.returncode,1,run.stderr)
        self.assertEqual(json.loads(run.stdout)['failed'],1)
        self.assertEqual(self.cli(*args).returncode,2)
        (self.base/'missing.csv').write_text('x\n2\n')
        retry = self.cli('--trusted-benchmark','--retry-failed','first/batch.json','--output','retry')
        self.assertEqual(retry.returncode,0,retry.stderr)
        self.assertTrue((self.base/'retry/missing/output/results/test.pdf').is_file())
        self.assertFalse((self.base/'retry/ok').exists())
        self.assertTrue((self.base/'first/ok/output/results/test.pdf').is_file())
