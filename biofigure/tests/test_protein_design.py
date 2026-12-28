"""Offline routing and input boundaries for BioFigure's structure panels."""
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

MODULE = Path(__file__).resolve().parents[1]/'scripts/protein_design.py'
spec = importlib.util.spec_from_file_location('protein_design', MODULE)
protein = importlib.util.module_from_spec(spec)
spec.loader.exec_module(protein)


class ProteinDesignTests(unittest.TestCase):
    def test_requests(self):
        for i, request in enumerate(('RNR 构象景观', '光系统 II 的膜面结构', '轴丝九重排布',
                '线粒体小亚基分阶段', 'Pex1-Pex6 构象变化', '画9b4h', '端粒酶二聚体', '核孔复合体的单辐'), 1):
            with self.subTest(request=request):
                self.assertTrue(protein.route(request))
                result = protein.plan(request)
                self.assertFalse(result['render_authorized'])
                card = result['candidates'][0]
                self.assertEqual(card['id'],f'BENCH-protein-{i:02d}-20261226')
                for field in ('palette','assembly','models','requires','limit','doi','source'):
                    self.assertTrue(card[field])

    def test_explicit_card_and_fallback(self):
        ident = 'BENCH-protein-07-20261226'
        self.assertEqual(protein.plan('9B4H',case=ident)['candidates'][0]['id'],ident)
        self.assertFalse(protein.route('9B4H',case='unrelated'))
        self.assertTrue(protein.plan('蛋白设计专家')['methods'])
        with self.assertRaises(ValueError):
            protein.plan(case='BENCH-protein-not-a-card')

    def test_other_domains(self):
        for request in ['MST1 单细胞 UMAP','Pex6 蛋白丰度热图','基因组热图','蛋白组学火山图',
                        'RNR gene expression heatmap','画 DNA 双螺旋','ABC9B4H2']:
            self.assertFalse(protein.route(request),request)

    def test_density_cif_and_missing_input(self):
        with TemporaryDirectory() as t:
            f = Path(t)/'volume.cif'
            with self.assertRaises(ValueError):
                protein.plan(input_file=f)
            f.write_text(''.join(f'_volume_data_3d_info.sample_count[{i}] {v}\n' for i,v in enumerate((135,152,156))))
            data=protein.plan(input_file=f)
            self.assertEqual(data['input']['kind'],'volume-cif')
            self.assertEqual(data['input']['grid'],[135,152,156])
            self.assertNotIn('chains',data['input'])
            self.assertTrue(protein.route('',Path(t)/'model.map.gz'))


if __name__=='__main__':
    unittest.main()
