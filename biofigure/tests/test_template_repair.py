import json,sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scripts'))
import reuse_templates as m
class RepairBinding(unittest.TestCase):
 def setUp(self):
  self.t=tempfile.TemporaryDirectory();self.addCleanup(self.t.cleanup);self.p=Path(self.t.name)
  for n in ['source.png','draft.png','render.R']:(self.p/n).write_text(n)
  self.case=dict(case_id='c',source_figure=str(self.p/'source.png'),renderer=str(self.p/'render.R'),template_root=str(self.p))
  self.report=dict(case_id='c',for_preparation_id='fresh',status='REVISE',reference=dict(path=str(self.p/'source.png'),sha256=m.sha(self.p/'source.png')),draft=dict(path=str(self.p/'draft.png'),sha256=m.sha(self.p/'draft.png')),renderer=dict(path=str(self.p/'render.R'),sha256=m.sha(self.p/'render.R')),reviewer=dict(artifact_opened=True,observation='Old export has a visible forbidden footer.'),defects=[dict(bbox=[0,.9,1,1],issue='Footer text on scientific canvas',fix='Move provenance to metadata')],inherit_quality=False)
  self.path=self.p/'review.json'
 def check(self):
  self.path.write_text(json.dumps(self.report));return m.validate_repair(dict(repair_review=dict(path=str(self.path),sha256=m.sha(self.path))),self.case,'fresh')
 def test_explicit_review_permits_new_repair_not_quality_inheritance(self):self.assertEqual(self.check(),[])
 def test_old_pass_cannot_authorize_repair(self):
  self.report['status']='PASS';self.assertTrue(self.check())
 def test_other_invocation_is_rejected(self):
  self.report['for_preparation_id']='old';self.assertTrue(self.check())
 def test_changed_draft_rejected(self):
  (self.p/'draft.png').write_text('changed');self.assertTrue(self.check())
 def test_empty_defect_list_rejected(self):
  self.report['defects']=[];self.assertTrue(self.check())
 def test_quality_inheritance_rejected(self):
  self.report['inherit_quality']=True;self.assertTrue(self.check())
if __name__=='__main__':unittest.main()
