"""Select a structure-visualization method, inspect its required inputs or stage a verified drawing."""
import argparse
import gzip
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / 'atlas/protein-design.json'
COORDINATES = re.compile(r'\.(?:pdb|cif|mmcif)(?:\.gz)?$', re.I)


MAPS = re.compile(r'\.(?:map|mrc|ccp4)(?:\.gz)?$', re.I)


def inspect_input(f):
    """Inspect only a supplied file. An EM density server CIF is not an atom table."""
    if not f.is_file() or not f.stat().st_size:
        raise ValueError('Missing or empty input: '+str(f))
    meta = dict(path=str(f.resolve()), coordinate_extension=bool(COORDINATES.search(f.name)))
    if MAPS.search(f.name):
        meta['kind'] = 'volume'
        try:
            import mrcfile
        except ImportError:
            meta['inspection'] = '需要 mrcfile 检查体素大小和轴序，当前仅匹配文件名'
        else:
            with mrcfile.open(f,header_only=True) as m:
                h = m.header
                meta.update(grid_crs=[int(h.nx),int(h.ny),int(h.nz)],
                            axis_order=[int(h.mapc),int(h.mapr),int(h.maps)],
                            voxel_A=[float(m.voxel_size[k]) for k in 'xyz'],
                            origin_A=[float(h.origin[k]) for k in 'xyz'])
                if min(meta['grid_crs']) <= 0 or min(meta['voxel_A']) <= 0 or sorted(meta['axis_order']) != [1,2,3]:
                    raise ValueError('Check volume dimensions, voxel spacing and axis order')
        return meta
    if not meta['coordinate_extension']:
        meta['kind'] = 'other'
        return meta
    opener = gzip.open if f.suffix.lower()=='.gz' else open
    with opener(f,'rb') as stream:
        header = stream.read(32768).decode('ascii','ignore')
    if '_volume_data_3d_info.' in header:
        counts = dict(re.findall(r'_volume_data_3d_info.sample_count\[([012])\]\s+(\d+)',header))
        if len(counts)!=3 or any(int(v)<=0 for v in counts.values()):
            raise ValueError('Invalid volume CIF sample counts')
        meta.update(kind='volume-cif',grid=[int(counts[k]) for k in '012'],
                    inspection='体数据头已读取，配准前核对轴序、原点和体素间距')
        return meta
    meta['kind'] = 'coordinates'
    try:
        import gemmi
    except ImportError:
        meta['inspection']='需在有 gemmi 的环境检查链和残基，当前只检查文件'
    else:
        model=gemmi.read_structure(str(f))
        if not len(model) or not model[0].count_atom_sites():
            raise ValueError('No coordinate sites in the input')
        meta.update(models=len(model),chains=[c.name for c in model[0]],
                    atom_sites=model[0].count_atom_sites(),assemblies=[a.name for a in model.assemblies])
    return meta


def library():
    data = json.loads(CATALOG.read_text(encoding='utf8'))
    folder = (ROOT.parent / data['local_gallery']).resolve()
    if not folder.is_relative_to(ROOT.parent):
        raise ValueError('Invalid local structure gallery path')
    return data['cases'], folder


def directory_for(ident):
    if not ident or not ident.startswith('BENCH-protein-') or not CATALOG.is_file():
        return None
    cases, folder = library()
    return folder if ident in cases and (folder / 'gallery.json').is_file() else None


def model_hits(text, models):
    # Unicode word boundaries reject Chinese next to an accession.
    return [k for k in models if re.search(r'(?<![A-Za-z0-9])' + re.escape(k) + r'(?![A-Za-z0-9])', text, re.I)]


def route(text, input_file=None, case=None):
    if case:
        return case in library()[0]
    if input_file and (COORDINATES.search(str(input_file)) or MAPS.search(str(input_file))):
        return True
    if re.search(r'蛋白质?(?:设计|结构绘图|绘图)专家',text):
        return True
    if re.search(r'蛋白质?组学|蛋白丰度|表达矩阵|蛋白表达|UMAP|火山图|基因组|单细胞|表达量|热图|heat[ -]?map|volcano|single.cell|proteomic',text,re.I):
        return False
    if re.search(r'蛋白质?(设计|绘图专家|结构|复合物|分子表面|三维)|分子结构|冷冻电镜|Baker|PyMOL|mmCIF|protein (structure|design|filament)|cryo-?EM|PDB[ _-]?[0-9][a-z0-9]{3}',text,re.I):
        return True
    if re.search(r'核孔复合体|端粒酶二聚体|轴丝|双构象|构象景观|构象变化|RNR.{0,8}构象|MST1|Pex1|Pex6|mtSSU|PSII|线粒体核糖体|线粒体小亚基|蛋白纤维|光系统.?II|核糖体装配|双螺旋纤维|nuclear pore|axoneme|mitoribosome|telomerase dimer|conformational (change|landscape)',text,re.I):
        return True
    return any(model_hits(text,v['models']) for v in library()[0].values())


def plan(text='',case=None,input_file=None):
    cases,folder=library()
    if case and case not in cases:
        raise ValueError('Unknown structure card: '+case)
    scores=[]
    filename = Path(input_file).name if input_file else ''
    for ident,item in cases.items():
        matches=[k for k in item['keywords'] if k.lower() in text.lower()]
        known=model_hits(text+' '+filename,item['models'])
        if (case and ident==case) or (not case and (matches or known)):
            scores.append((100 * len(known) + sum(map(len,matches)),ident))
    note=dict(expert='protein-design',scope='蛋白质结构可视化与组图',family='multipanel',
              primary_domain='protein-structure',advisory_only=True,render_authorized=False,
              checks=['核对物种、组装、坐标单位、链与残基键','区分模型、独立配准、实测密度和推测位置',
                      '锁定相机、视野和语义色，单独复核切片、文字、标尺及最终组图'],
              candidates=[])
    if input_file:
        note['input']=inspect_input(Path(input_file))
    installed=set()
    if (folder/'gallery.json').is_file():
        installed={q['id'] for q in json.loads((folder/'gallery.json').read_bytes())['figures']}
    for _,ident in sorted(scores, reverse=True)[:3]:
        note['candidates'].append(dict(id=ident,**cases[ident],local=ident in installed,
          handoff=['biofigure','find','--cards','--offline','--case-id',ident,'--handoff']))
    note['next']='按候选卡核对输入，保留坐标变换并完成 prepare 与 CP2。' if scores else '单模型用 biofigure structure。若要组合多视角，先确定要展示的差异和可用坐标。'
    if not scores:
        note['methods']={k:v['title'] for k,v in cases.items()}
    if note.get('input',{}).get('kind','').startswith('volume'):
        note['next']='已识别密度体。独立显示先确认阈值和单位，叠合结构还需对应坐标与配准变换。'
    return note


if __name__=='__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--list',action='store_true')
    cli.add_argument('--request',default='')
    cli.add_argument('--case-id')
    cli.add_argument('--input',type=Path)
    cli.add_argument('--reuse-dir',type=Path)
    a=cli.parse_args()
    try:
        if a.list:
            result={k:v['title'] for k,v in library()[0].items()}
        else:
            result=plan(a.request,a.case_id,a.input)
            if a.reuse_dir:
                if not a.case_id:
                    cli.error('--reuse-dir requires --case-id')
                from gallery_reference_cards import gallery_cards
                from gallery_handoff import handoff_fields, stage_reference
                cards=gallery_cards('',case_id=a.case_id,offline=True)
                result['working_copy']=stage_reference(handoff_fields(cards),a.reuse_dir)
        print(json.dumps(result,ensure_ascii=False,indent=2))
    except (RuntimeError,ValueError,OSError) as exc:
        cli.error(str(exc))
