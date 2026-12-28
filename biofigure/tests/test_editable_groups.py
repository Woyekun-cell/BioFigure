import sys
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
from check_editable_groups import inspect
from route_figure import route


class EditableGroupTests(unittest.TestCase):
    def setUp(self):
        self.parts = {'fly-a': ['wings', 'body'], 'fly-b': ['head'], 'gut': ['midgut']}
        self.svg = ET.fromstring("""<svg>
            <g id="fly-a"><g id="wings"><path id="wing-tip"/></g><path id="body"/></g>
            <g id="fly-b"><path id="head"/></g><g id="gut"><path id="midgut"/></g>
        </svg>""")

    def test_object_owns_parts_and_can_move_independently(self):
        self.assertEqual(inspect(self.svg, self.parts), [])
        self.svg[0].append(self.svg[1])
        self.svg.remove(self.svg[1])
        self.assertTrue(any('fly-b' in e for e in inspect(self.svg, self.parts)))

    def test_outer_row_is_not_a_draggable_specimen(self):
        row = ET.Element('g', id='top-row')
        row.extend(self.svg)
        self.svg[:] = [row]
        errors = inspect(self.svg, self.parts)
        self.assertEqual(len(errors), 3)
        self.assertTrue(all('top-level' in e for e in errors))

    def test_wing_left_outside_or_in_wrong_fly(self):
        wing = self.svg[0][0]
        self.svg[0].remove(wing)
        self.svg[1].append(wing)
        self.assertTrue(any('wings' in e for e in inspect(self.svg, self.parts)))

    def test_native_group_not_flattened_or_locked(self):
        tree = ET.fromstring("""<spTree><grpSp>
          <nvGrpSpPr><cNvPr name="gut"/><cNvGrpSpPr/></nvGrpSpPr>
          <sp><nvSpPr><cNvPr name="midgut"/></nvSpPr></sp>
        </grpSp></spTree>""")
        plan = {'gut': ['midgut']}
        self.assertEqual(inspect(tree, plan, ppt=True), [])
        lock = ET.SubElement(tree[0][0][1], 'grpSpLocks', noMove='1')
        self.assertTrue(any('locked' in e for e in inspect(tree, plan, ppt=True)))
        tree[0][0][1].remove(lock)
        tree[0][1].tag = 'pic'
        self.assertTrue(any('picture' in e for e in inspect(tree, plan, ppt=True)))
        row = ET.Element('grpSp')
        row.extend(tree)
        tree[:] = [row]
        self.assertTrue(any('top-level' in e for e in inspect(tree, plan, ppt=True)))

    def test_routing_reaches_the_rule_for_drawing_revision_and_review(self):
        skill = (ROOT/'SKILL.md').read_text(encoding='utf-8')
        ref = 'references/schematic-mechanism.md'
        self.assertIn(ref+'#可编辑对象重建', skill)
        for op in ('reproduce', 'revise', 'review'):
            request = dict(operation=op, primary_domain='schematic-mechanism',
                           primary_role='mechanism', backend='R', deliverable='editable-vector')
            result = route(request)
            self.assertIn(ref, result['modules'])
            self.assertIn('critics/mechanism.md', result['critics'])
        for text in (skill, (ROOT/ref).read_text(encoding='utf-8')):
            for name in ('Scientific Illustrator', 'cell_su7', 'check-objects'):
                self.assertIn(name, text)


if __name__ == '__main__':
    unittest.main()
