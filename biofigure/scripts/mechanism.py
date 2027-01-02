"""Prepare an evidence-bounded ImageGen or editable drawing brief. Only the host invokes tools."""
import argparse
from collections import Counter
from graphlib import CycleError, TopologicalSorter
import json
from pathlib import Path
import re
import subprocess
import sys
from xml.etree import ElementTree as ET

from mechanism_library import FAMILY, LAYOUTS, digest, inspect_image, recommend

SKILL = 'skills/biofigure-mechanism/SKILL.md'
MODES = ('imagegen','editable','both','prompt')
DIAGRAM_STYLE = re.compile(r'bio[ -]?render',re.I)
DIAGRAM_BRIEF = (
    'Polished original BioRender-style 2D vector illustration on white. Let the curved anatomy guide the eye. '
    'Preserve internal landmarks even in small supporting views. Use fine, color-matched outlines on matte fills. '
    'For subtle volume draw two or three adjacent tones of one hue, with a narrow inset color plane at folds. '
    'Keep open faces clean and evenly colored. Use selective occlusion '
    'and line weight: crisp foreground, subtler middle layer, delicate low-contrast background. '
    'Concentrate detail at the action and open breathing room along the reading path. '
    'Use compact regular charcoal Arial, directly beside each subject. Fine text leaders touch their targets, '
    'never arrowheads or floating dots. Keep all lettering inside white margins. '
    'No giant headings, decorative frames, light source, specular glints, glow, cast shadows or 3D rendering.')
SURFACES = {
    'membrane':'Keep both faces legible. At bilayer scale align lipid heads and delicate tails to the '
               'membrane curvature. Nest any specified carrier between flanking lipids. Differentiate its '
               'lobes by hue and a fine inner seam. Never invent a pore or hide a transport path.',
    'cell':'Use a pale wash inside a finely layered contour. Retain the specified organelles and interior '
           'texture at both scales. Keep background structures quiet but identifiable.',
    'condensate':'Show a local increase in density. Leave small interstices between individually readable '
                 'molecules within a pale shared tint. No enclosing line, solid clumps, lumen or liquid shine.',
    'filament':'Keep the strand continuous and the rhythm fine. At a crossing use one clean underpass, '
               'no dark junction dot or implicit binding.',
    'protein':'Keep a distinctive lobed silhouette with a midtone face and a small deeper tone at a recess. '
              'Preserve identifiable features and avoid puzzle-piece joints or implied atomic detail.',
}


def surface_keys(scene):
    if DIAGRAM_STYLE.fullmatch(scene.get('style','BioRender')):
        return [k for k,n in scene['entities'].items() if 'surface' in n]
    return []


REQUEST = re.compile(r'机制(?:示意|模式|假说)?图|机理图|图形摘要|图文摘要|科研插图|信号通路图|工作模型图|'
                     r'graphical abstract|mechanis(?:m|tic) (?:diagram|figure|illustration|model|schematic)|pathway diagram|'
                     r'(?:生物|信号|调控|通路|运输|跨膜转运|细胞通讯|受体|反馈)示意图|'
                     r'(?:image\s*gen|生图).{0,18}(?:机制|通路|细胞|生物插图)',re.I)
CASE = re.compile(r'(?<![a-z0-9])GA-\d{3}(?!\d)',re.I)
ABSTRACT_ONLY = re.compile(r'(?:读|看|用|给|基于|根据|通过|依靠|依据|从|按)(?:这(?:段|篇)|这份)?(?:论文|文章|文献)?的?(?:文字|中文|英文)?摘要|'
                           r'(?:论文|文章|文字)的?摘要.{0,10}(?:生成|画|绘制)|(?<!图形)(?<!图文)摘要(?:生图|盲画|绘图)|'
                           r'(?<!graphical )\babstract[- ]only\b|(?:from|using) (?:just |only )?(?:the |this |an )?abstract\b',re.I)


BLIND = re.compile(r'盲画|盲绘|盲测.{0,12}(?:机制图|图形摘要)|(?:先)?(?:不要|不|别)(?:提前|先)?看.{0,12}(?:原图|机制图|作者的图)|'
                   r'只(?:看|读|根据|依据)(?:论文的?)?(?:正文|文字)|blind (?:drawing|illustration)|without (?:seeing|viewing) the (?:original|figure)',re.I)
CELL = re.compile(r'(?:cell|sell)[ _-]*(?:su|苏)\s*(?:7|七)',re.I)
EDITABLE = re.compile(r'可编辑|矢量|对象分组|重编组|原生对象|editable|draw\.?io|pptx?|powerpoint|svg|scientific illustrator|'+CELL.pattern,re.I)
IMAGE_FILE = re.compile(r'图片|位图|原图|上一次|上次|上一[张幅]|刚才|这张|这幅|现成|已[有经]|生成的图|画好的图|'
                        r'png|jpe?g|webp|raster|image\b|(?:this|existing) (?:svg|diagram|illustration|figure)',re.I)
CONVERT = re.compile(r'转(?:为|成|换)?|复刻|重建|重编组|复现|做成|convert|\bto\b',re.I)
AFTER_DRAWING = re.compile(r'(?:画完|画好|生成完|生图后|出图后|先.{0,12}(?:生成|生图|画)(?!\s*(?:可编辑|矢量|svg|ppt))).{0,18}?(?:再|转|后|然后)|'
                           r'(?:画|绘制|生成)(?:一张)?(?:科研)?(?:机制图|图形摘要).{0,8}(?:再|然后|并).{0,5}转',re.I)
IMAGE_EXTENSIONS = ('.png','.jpg','.jpeg','.webp','.tiff','.tif','.svg','.pptx','.drawio','.pdf')
VECTOR_LOOK = re.compile(r'矢量(?:插图|图)?(?:的)?(?:形式|风格|质感|画法|效果|感)|vector[ -]style',re.I)
RASTER = re.compile(r'image\s*gen|生成底图|先.{0,5}生图|先出图|位图|栅格|raster|'
                    r'先(?:帮我|给我)?(?:生成|画|绘制)(?:(?!矢量|可编辑|svg|pptx).){0,26}(?:再|然后|之后|接着|后转)|'
                    r'(?:generate|draw|render) (?:an? |the )?(?:image|diagram|illustration|figure|mechanism diagram).{0,10}then',re.I)
VERBAL_ACTIONS = {'required_for':'necessity established, sufficiency unspecified',
                  'fate':'cell identity transition, not a signal or migration',
                  'regulate':'direction of regulation only, no positive or negative sign specified'}
MARKS = {'activate':'arrow','recruit':'arrow','inhibit':'bar','transport':'arrow','bind':'line',
         **dict.fromkeys(VERBAL_ACTIONS,'arrow'),
         'support':'arrow','secrete':'arrow',
         'modify':'arrow','deposit':'arrow',
         'associate':'line','locate':'leader','order':'sequence','coobserve':'none','unknown':'question'}
ACTION_KINDS = {'activate','inhibit','transport','recruit','bind','modify','deposit','support','secrete','regulate','fate'}
LEVELS = {'direct':ACTION_KINDS|{'required_for'}, 'inferred':ACTION_KINDS, 'hypothesis':ACTION_KINDS,
          'association':{'associate','coobserve'},'descriptive':{'order','locate','coobserve'},
          'unresolved':{'unknown','coobserve'}}
CHECKS = ['compartments_and_orientation','evidence_and_no_extra_claims','scale_and_condition',
          'type_and_clearance','colors_and_identity','no_invented_data']
CONTRASTS = ('denser','more_connected','closer')
VIEW_FIELDS = ('sequence','together','contact',*CONTRASTS)
LENGTH = re.compile(r'(?<![\w.,<>≤≥~±])([1-9]\d*)(?:\s*[-–−]\s*([1-9]\d*))?\s*(nt|bp)\b')
BASE_UNITS = {'nt':{'nt','nucleotide','nucleotides','碱基','核苷酸'},'bp':{'bp','base pair','base pairs','碱基对'}}
STAGES = re.compile(r'先后募集|依次募集|有序阶段|时间序列|随时间|先.{1,12}(?:随后|再).{1,8}(?:释放|募集|解离|结合)|time course|stepwise recruitment',re.I)
OCCUPANCY = re.compile(r'(?:占位|饱和|浓度梯度|occupancy|saturat).{0,24}(?:对比|比较|饱和|versus| vs\b)|'
                       r'(?:对比|比较|compare).{0,18}(?:占位|饱和|浓度梯度|occupancy|saturat)',re.I)
ID = re.compile(r'[a-zA-Z][a-zA-Z0-9_-]*')


def abstract_only(text):
    if re.search(r'(?:不[要必用]?|无需|别)(?:只|仅读|根据|用).{0,6}摘要|摘要(?:和|及|与|、|\+)(?:正文|全文|图注|结果)',text):
        return False
    return bool(ABSTRACT_ONLY.search(text))


def positives(text):
    text=re.sub(r'(?:不要|不需要|不做|不用|无需|别|不使用|do not |no |without )\s*(?:用|调用|使用|真的|实际|use )?'
                r'\s*(?:image\s*gen|生图|出图|可编辑|矢量|pptx?|svg|editable)',' ',text,flags=re.I)
    return re.sub(r'(?:不要|不需要|不做|不用|别画|无需|不画|不使用|不要用|do not use |no |without )'
                  r'(?:(?!只要|只做|只画|而是|改用|直接|只给)[^，,。；;。\n]){0,30}',' ',text,flags=re.I)


def route(text,case=None,has_image=False):
    if case:
        return bool(CASE.fullmatch(case))
    active=positives(text)
    if abstract_only(text) and re.search(r'生图|画一张图|生成图|绘制插图|image\s*gen',active,re.I):
        return True
    if BLIND.search(text) and REQUEST.search(text) and re.search(r'盲画|盲绘|image\s*gen|画一张|绘制',active,re.I):
        return True
    previous=has_image or IMAGE_FILE.search(active) or CELL.search(active)
    restyle=DIAGRAM_STYLE.search(active) and re.search(r'示意图|插图|重画|改成|改为|通路|细胞|机制|schematic|illustration',active,re.I)
    convert=(previous or AFTER_DRAWING.search(active)) and EDITABLE.search(VECTOR_LOOK.sub('',active))
    return bool(REQUEST.search(active) or CASE.search(active)
                or ((restyle or convert) and not re.search(r'热图|散点图|柱状图|数据图|折线图|火山图|统计图',active)))


def mode_for(text):
    wanted=positives(text)
    wants_prompt=re.search(r'提示词|\bprompts?\b',wanted,re.I)
    forbid=re.search(r'(?:不(?:要|用|必|需|使用|调用)?|无需|别|禁止|暂缓|先停)[^，,。；;\n]{0,8}'
                     r'(?:image\s*gen|生图|出图|画图|生成图(?!题|注|例|表)|绘制)|(?:without|no|do not|don.t)\s+(?:use |call )?(?:image\s*gen|render|generate|drawing|images?)',text,re.I)
    if wants_prompt and (forbid or not re.search(r'(?:然后|接着|再|并|and |then ).{0,12}(?:画|生成|出图|生图|render|generate)|image\s*gen\s*画完',wanted,re.I)):
        return 'prompt'
    edit=EDITABLE.search(VECTOR_LOOK.sub('',wanted))
    raster=not forbid and (RASTER.search(wanted) or (edit and AFTER_DRAWING.search(wanted)))
    if raster and re.search(r'(?:只|仅)(?:想|需|要|让|通过|采用|调用|使用|用)*\s*(?:这个\s*)?image\s*gen|'
                            r'(?:(?:等我|待我|经我|等用户).{0,8})?(?:确认|认可|同意|验收|批准)后.{0,8}(?:再|转|做)|'
                            r'image\s*gen(?:erator)? only',wanted,re.I):
        return 'imagegen'
    if edit and (CONVERT.search(wanted) or re.search(r'生成的|画好的|上一张|刚才',wanted)) and not AFTER_DRAWING.search(wanted):
        if IMAGE_FILE.search(wanted) or re.search(r'现有|已生成|生成的|画好的|existing|previous',wanted,re.I):
            return 'editable'
    if edit and raster:
        return 'both'
    if raster:
        return 'imagegen'
    if edit or re.search(r'复刻|复现|一比一|重建|recreate',wanted,re.I):
        return 'editable'
    if forbid:
        return 'prompt'
    return 'imagegen'


def art_direction(text,pinned):
    active=positives(text)
    diagram='参照 BioRender 的二维矢量插图。同色相邻色阶、轮廓和局部遮挡形成轻微层次，去除亮斑和发光边。保留内部结构与疏密过渡，按关键实体指定 surface。'
    keep='先看原图。只改所指部位，保留其余轮廓、配色、层次和标签。'
    if pinned and re.search(r'只(?:改|动|调整|修)|其余保留|其他不变|局部修改',text):
        return keep
    if re.search(r'纯线稿|线描|line art',active,re.I):
        return '按指定线稿处理，用线宽和留白区分前后。'
    custom=re.search(r'水彩|手绘|写实|watercolor|photoreal',active,re.I)
    if custom:
        return '按指定的'+custom.group()+'画法与明暗限制处理，单独核对形态与科学关系。'
    if re.search(r'纯平面|扁平|flat (?:design|art|colors?)',active,re.I):
        return '按指定的平面画法，用轮廓、留白和色块分组引导视线。'
    if DIAGRAM_STYLE.search(active):
        return ('保留指定图的科学内容与相对位置。' if pinned else '')+diagram
    if VECTOR_LOOK.search(active) or re.search(r'(?:稍微|一点|轻微).{0,9}立体感|(?:去掉|减少|不要|不加|太多).{0,10}光效',text):
        return ('保留原图的结构、位置与标签。' if pinned else '')+diagram
    if re.search(r'高光太|光影太|太多(?:的)?光影|太\s*AI|(?:去掉|减少|不要|不加)(?:加)?(?:反光|光泽|高光|阴影|立体)|without highlights|less glossy',text,re.I):
        return keep if pinned else diagram
    if re.search(r'高光|立体感|三维插画|3D render|volumetric',active,re.I):
        return '按指定风格保留体积和高光层次，确保膜的交界与信号线清晰。'
    if DIAGRAM_STYLE.search(text):
        return '遵循明确指定的画法，单独核对形态与科学关系。'
    if pinned:
        return keep
    return diagram


def plan(text,case=None,images=(),no_search=False,layout=None,mode=None,source=None):
    if not text.strip():
        raise ValueError('绘图需求为空')
    explicit=CASE.findall(positives(text))
    if case:
        explicit.append(case)
    if len(set(x.upper() for x in explicit))>1:
        raise ValueError('多个指定案例请逐个按 ID 读取，分别注明借用的层')
    case=explicit[0].upper() if explicit else None
    paper_default=(not (case or images or source) and
                   re.search(r'(?:根据|通过|基于|读完|用)(?:这篇|该篇|我的)?(?:论文|文章|文献).{0,12}(?:画|生成|绘制)',text) and
                   not re.search(r'正文|全文|图注|原图|复现|参考图|结果|不要.{0,4}摘要',text))
    abstract=abstract_only(text) or bool(paper_default)
    blind=abstract or bool(BLIND.search(text))
    selected=mode or mode_for(text)
    if source and source.suffix.lower() in IMAGE_EXTENSIONS:
        images=[*images,source]
    if blind and (case or images):
        raise ValueError('盲画须先隔离原图和图注，只传指定范围的文字。揭图后再指定图卡或图像。')
    if source and not source.exists():
        raise ValueError('输入不存在 '+str(source))
    avoid=bool(re.search(r'不参考|不查库|不另选|without references',text,re.I))
    anchored=not blind and bool(case or images or re.search(r'上一张|刚才那张|这张图|原图',text))
    pinned=anchored or (not blind and avoid)
    active=positives(text)
    if not (case or images or layout):
        if STAGES.search(active):
            layout='sequence'
        elif OCCUPANCY.search(active):
            layout='paired'
    if (not (case or images or layout) and re.search(r'旁分泌|自分泌|paracrine|autocrine',active,re.I)
            and re.search(r'反馈|调控环|feedback|circuit',active,re.I)
            and not re.search(r'跨膜|囊泡|转运|vesicle|transport',active,re.I)):
        layout='circuit'
    hints=recommend(active,case,images,no_search or blind or avoid or (pinned and not images),layout)
    checks=[hints['guide']['check']] if hints['guide'] else ['按文字摘要确定主构图' if abstract else '按正文确定主构图']
    if selected in ('imagegen','both') and not blind and (anchored or re.search(r'质感|层次|返修|美观|polish|refine',active,re.I)):
        checks.append('返修先核对用户选定的基准图。用 revision 区分保留项和改进项，逐项比较原图与缩图。'
                      '科学项增加、反光减少或版本较新都不能证明更美观。')
    if abstract:
        checks.append('仅用文字摘要。按摘要句子编号登记 abstract_sentences 和 claims 来源，禁用正文、图片、图注、结果摘录、图形摘要与图库。')
        checks.append('区分信号来源、介质和真正的响应者。结局必须读得出作用方向，不能用指回组织的标签线替代。')
        checks.append('逐句核对机制与实际表型。功能不得只画成名称，分支写明对象和条件。记录删去的摘要结论及取舍。')
    elif blind:
        checks.append('仅用过滤后的正文。先列 claims 和评分规则，保留一次首稿及回读后再打开原图、图注或摘要图。')
    if any('tentative_match' in r for r in hints['images']):
        checks.append('发现相似的库内构图。按候选 ID 查原图，逐一核对地标、标签和箭头后再决定是否复用源文件。')
    for cue,check in [
            (r'凝聚|相分离|密度|解聚|网络|支架|邻近|接近|聚集|condensate|phase separation|proximity|scaffold|density',
             '按证据选 surface。两态局部疏密用 denser，网络连通差用 more_connected，两对分子近远用 closer。遮住字看缩图，勿把邻近画成结合。'),
            (r'动态|阶段|先后|依次|早期|晚期|占位|饱和|时序|时间序列|随时间|stepwise|occupancy|time course',
             '先分清时间、功能状态与占位条件。确有先后才登记 sequence。固定比例和方向，放大另设局部视图。'),
            (r'共同|协同|配合|多分子|复合物|共同募集|cooperat|concerted|together',
             '把有共同结果的各参与者逐一登记到 together，写清分工。共同出现不能直接推成协同或结合。'),
            (r'接触|贴合|沟槽|系留|分离|断裂|开口|contact|tether|groove|scission',
             '几何关系用局部剖面核对。必须看清相接的两个实例才填 contact，来源箭头不能替代接触位置。'),
            (r'必要|依赖|必须|require[sd]?|necessary|indispensable',
             '确认谁是谁的必要条件。用 required_for 加线旁短语，普通促进箭头不能表达必要性。'),
            (r'分泌|转分化|分化成|secrete|differentiation',
             '区分来源细胞、分泌物、接受者与结局。身份转换用 fate，分泌用 secrete，按作用写 claims.links。'),
            (r'正文|论文|顶刊|盲画|盲绘|paper|article',
             '从研究问题反推必要条件、关键作用和具体表型。每项结论用 claims 绑定可见实体，记录来源。'),
            (r'分子调控|多靶|双靶|修饰|位点|磷酸化|甲基化|乙酰化|泛素化|亚硝基化|phosphorylat|methylat|acetylat|ubiquitinat|nitrosylat|molecular regulation',
             '用 modify 表示底物修饰，deposit 表示靶点沉积。沿供体、中间体、各底物逐一查 mark 和位点。多状态用独立实例和 marks，区分修饰、活性和丰度。'),
            (r'分子调控|拮抗|合相|多靶|双靶|反馈|分支|coalescence|antagonist|molecular regulation',
             '同一终点的相反作用分侧落笔。同一主体的不同状态保持轮廓，条件贴近分支。逐条从结局反查，排除无依据的第二条路径。'),
            (r'不(?:会|能|足以)?(?:促进|激活|抑制|证明|说明|支持|代表)|未(?:发现|证实|证明)|无证据|没有证据|no evidence|does not|did not',
             '先读否定作用在哪个对象、关系或条件。未证明激活不等于证明抑制，未见差异也不等于两组等效。'),
            (r'未测|未检测|未评估|只在|仅在|只有|not (?:tested|measured|assessed)|only in',
             '锁定条件和范围，区分未测、低于检出限和明确缺失。不能用消失、灰掉或打叉暗示未测组没有该对象。'),
            (r'先后|早于|晚于|先出现|随后|先.{1,8}后|时间顺序|precedes?|followed by|before|after|subsequent|transient',
             '区分先后和调控。独立时间点并列，只有实测追踪才画同一对象的路径。有明确早晚的反向作用要逐支标出先后，不能凭摘要补时间曲线。'),
            (r'方向不明|方向未知|方向未定|无法确定方向|unknown direction|direction (?:is )?unknown',
             '方向不明时不画箭头，包括虚线箭头。用并列和图注保留未知。'),
            (r'相关|共表达|共定位|富集|associated|correlat|co.?express|co.?locali|enrichment',
             '先圈出只有相关、表达或定位证据的那一对。用无向联系或并列，不能补因果或结合。'),
            (r'预测|假说|可能|推测|未验证|推断|hypoth|suggest|predict|putative',
             '先核方向是否有依据。有方向的推测画虚线，方向未明则留在图注中。'),
            (r'跨膜|受体|膜侧|腔面|囊泡|入核|转运|membrane|receptor|vesicle|lumen',
             '区分膜上、膜内和腔内。用 start_at 或 end_at 锁定关键线端的膜侧，核实通量证据，不能把位置差异直接连成运输。'),
            (r'显微|条带|真实数据|结构坐标|micrograph|western blot|\bPDB\b',
             '实测或精确结构区域单独保留，不交给 ImageGen 补绘。')]:
        if re.search(cue,text,re.I) and check not in checks:
            checks.append(check)
    read='read sources and inspect supplied images'
    if blind:
        read='read the text abstract only' if abstract else 'read filtered prose only'
        read+=' and freeze the comparison criteria'
    steps=[read,
           'map the biological question, condition and observable outcome to visible anchors',
           'freeze entities, compartments and signed evidence',
           'set the focal contrast, shape hierarchy and label placement',
           'biofigure mechanism build scene.json --output NEW_RUN']
    if selected in ('imagegen','both'):
        steps+=['host image_gen with reviewed prompt only','inspect and transcribe the actual image',
                'save first image and observations. Reveal the original only if a comparison was requested' if blind else
                'review meaning and appearance separately, repair and recheck']
    extra={}
    style=art_direction(text,anchored)
    # The same adapter handles approved ImageGen output and existing artwork.
    supplied=anchored or (not blind and bool(IMAGE_FILE.search(active) or CELL.search(active)
                                          or re.search(r'转(?:换)?(?:为|成|到)?\s*(?:可编辑|矢量|svg|ppt)',active,re.I)))
    if selected=='both' or (selected=='editable' and supplied):
        from mechanism_conversion import branch
        conversion=branch(active,selected,hints['images'])
        extra['conversion']=conversion
        if selected=='editable':
            style='逐区保留指定原图的轮廓、原色、细节、疏密与文字。禁止重新设计、另行描图或自行补画。'
            steps=['lock the supplied source and inventory its visible objects and text']
        checks+=['只用锁定的源图，分区检查增删、位置、颜色和连线。结构检查不能代替还原度。',
                 '位图必须有 cell_su7 的识别回执。未获上传、费用授权时停在本地准备，不走替代绘图。']
        steps+=['biofigure mechanism convert via '+conversion['branch'],
                'review the source against each rendered region, native text, groups and trial edits']
    elif selected=='editable':
        steps+=['design new native artwork from the evidence, then audit and trial move']
    return dict(agent='BioFigure',family=FAMILY,skill=SKILL,mode=selected,source=str(source) if source else None,
                advisory_only=True,render_authorized=False,needs_review=checks,
                art_direction=style,
                pinned=pinned,blind=blind,abstract_only=abstract,**hints,steps=steps,**extra)


def require(ok,msg):
    if not ok:
        raise ValueError(msg)


def field(obj,key):
    v=obj.get(key)
    require(isinstance(v,str) and v.strip() and v==v.strip() and '\n' not in v,'缺少或无效的单行字段 '+key)
    return v


def names(seq,key):
    require(isinstance(seq,list) and all(isinstance(v,str) and v.strip() and v==v.strip() and '\n' not in v for v in seq),key+' 必须为字符串列表')
    require(len(seq)==len(set(seq)),key+' 重复')
    return seq


def pretty(data):
    return json.dumps(data,ensure_ascii=False,indent=2)+'\n'


def mark(edge):
    kind,level=field(edge,'kind'),field(edge,'evidence')
    require(kind in LEVELS.get(level,()),f'证据与关系不兼容 {level}/{kind}')
    style=('dashed' if level in ('hypothesis','inferred') else
           'neutral' if kind in ('associate','order','locate') else 'solid')
    out=dict(start=edge['start'],end=edge['end'],tip=MARKS[kind],stroke=style)
    for key in ('start_at','end_at'):
        if key in edge:
            require(out['tip'] in ('arrow','bar'),'仅有向作用可指定线端位置 '+key)
            out[key]=field(edge,key)
    if kind in VERBAL_ACTIONS or (kind in ('activate','inhibit','support') and 'label' in edge):
        out['label']=field(edge,'label')
    return out


def target_marks(scene):
    """Index visible tags by physical instance. An explicit [] is an observed bare state."""
    tags={k:names(n['marks'],'marks '+k) for k,n in scene['entities'].items() if 'marks' in n}
    explicit=set(tags)
    for edge in scene['relations']:
        if edge['kind'] not in ('modify','deposit'):
            continue
        key,tag=edge['end'],field(edge,'mark')
        if key in explicit:
            require(tag in tags[key],'修饰与目标状态不符 '+key+' / '+tag)
        elif tag not in tags.setdefault(key,[]):
            tags[key].append(tag)
    for key,values in tags.items():
        sites=set()
        for tag in values:
            # Legacy relations may use a visual description instead of a printed symbol.
            if key not in explicit and '@' not in tag:
                continue
            parts=tag.split('@')
            require(len(parts)<=2 and all(p in scene['labels'] for p in parts),'标记或位点未登记 '+key+' / '+tag)
            if len(parts)==2:
                require(parts[1] not in sites,'同一位点有多种状态，请按实例拆开 '+key+' / '+parts[1])
                sites.add(parts[1])
    return tags


def strand_lengths(scene):
    """Only simple length labels on individual views; no inference from unrelated numbers."""
    spans={}
    for key,node in scene['entities'].items():
        label=node.get('label','')
        matches=LENGTH.findall(label)
        if len(matches)!=1 or re.search(r'[<>≤≥~±≈]|\d[.,]\d',label):
            continue
        start,end,unit=matches[0]
        low,high=int(start),int(end or start)
        require(low<=high,'长度区间顺序错误 '+key)
        count=node.get('count') if node.get('unit','').lower() in BASE_UNITS[unit] else None
        if count is not None:
            require(low<=count<=high,'碱基计数与长度标签矛盾 '+key)
        spans[key]=(low,high,count)
    return spans


def contrast_pair(kind,ids):
    # For proximity keep the two conditions ordered, but either partner can be named first.
    if kind=='closer':
        return frozenset(ids[:2]),frozenset(ids[2:])
    return tuple(ids)


def view_matches(kind,actual,wanted):
    if not (isinstance(actual,list) and len(actual)==len(wanted) and all(isinstance(v,str) for v in actual)):
        return False
    if kind in CONTRASTS:
        return contrast_pair(kind,actual)==contrast_pair(kind,wanted)
    return actual==wanted if kind=='sequence' else Counter(actual)==Counter(wanted)


def revision_keys(scene):
    revision=scene.get('revision')
    if 'revision' not in scene:
        return []
    require(isinstance(revision,dict) and set(revision)=={'preserve','improve'}
            and scene['mode'] in ('imagegen','both'),'revision 需为 ImageGen 返修分别列出 preserve、improve')
    keys=[]
    for group in ('preserve','improve'):
        items=revision[group]
        require(isinstance(items,dict) and items,'revision 缺少具体观察项 '+group)
        for key in items:
            require(isinstance(key,str) and ID.fullmatch(key) and key not in keys,'revision 项目 ID 无效或重复')
            field(items,key)
            keys.append(key)
    return keys


def validate(scene):
    require(isinstance(scene,dict),'需要 JSON 对象')
    for name in ('task','message','mode','layout','canvas','composition'):
        field(scene,name)
    for name in ('focus','style','lighting'):
        if name in scene:
            field(scene,name)
    require(scene['mode'] in MODES and scene['layout'] in LAYOUTS,'模式或构图不存在')
    revision_keys(scene)
    labels=names(scene.get('labels'),'labels')
    nodes=scene.get('entities')
    require(isinstance(nodes,dict) and nodes,'需要实体及位置')
    groups={}
    ids=set(nodes)
    for key,row in nodes.items():
        require(ID.fullmatch(key) and isinstance(row,dict),'无效实体 ID '+key)
        for name in ('what','where','source'):
            field(row,name)
        if 'label' in row:
            require(field(row,'label') in labels,'未登记标签 '+key)
        if 'surface' in row:
            require(field(row,'surface') in SURFACES,'未知 surface '+key)
        if 'count' in row or 'unit' in row:
            field(row,'unit')
            require(type(row.get('count')) is int and row['count']>0,'结构数量必须是正整数 '+key)
        parts=names(row.get('parts',[]),'parts')
        require(all(ID.fullmatch(p) and p not in ids for p in parts),'部件 ID 重复或格式错误 '+key)
        ids.update(parts)
        if scene['mode'] in ('both','editable'):
            require(parts,'需提前指定可编辑部件 '+key)
        groups[key]=parts
    require(isinstance(scene.get('relations'),list),'缺少 relations。无证据边用空列表')
    if 'abstract_sentences' in scene:
        total=scene['abstract_sentences']
        require(type(total) is int and total>0 and scene.get('claims'),'摘要模式须记录句数和逐项结论')
    stages=TopologicalSorter()
    contrasts=TopologicalSorter()
    gaps=set()
    contacts=set()
    if 'claims' in scene:
        claims=scene['claims']
        require(isinstance(claims,dict) and claims,'claims 需按结论 ID 记录')
        for key,c in claims.items():
            require(isinstance(key,str) and ID.fullmatch(key) and isinstance(c,dict),'无效结论 ID 或记录')
            field(c,'claim')
            field(c,'source')
            if 'abstract_sentences' in scene:
                refs=c['source'].split(',')
                require(all(re.fullmatch(r'S[1-9]\d*',s) and int(s[1:])<=total for s in refs),
                        '结论必须引自摘要中的有效句子编号，如 S1,S3 '+key)
            anchors=names(c.get('anchors'),'anchors')
            require(anchors and set(anchors)<=set(nodes),'结论缺少可见实体或引用了未知实体 '+key)
            if 'cue' in c:
                field(c,'cue')
            for prop in VIEW_FIELDS:
                if prop not in c:
                    continue
                ids=names(c[prop],prop+' '+key)
                require(len(ids)>=2 and set(ids)<=set(anchors),f'{key} {prop} 需要不同的可见锚点')
                if prop=='contact':
                    require(len(ids)==2,'contact 只能是一对相接的锚点 '+key)
                    contacts.add(frozenset(ids))
                if prop in CONTRASTS:
                    need=4 if prop=='closer' else 2
                    require(len(ids)==need,f'{key} {prop} 需要 {need} 个不同的比较实例')
                    high,low=contrast_pair(prop,ids)
                    contrasts.add((prop,low),(prop,high))
                    if prop=='closer':
                        gaps.update((high,low))
                if prop=='sequence':
                    for first,later in zip(ids,ids[1:]):
                        stages.add(later,first)
    seen={}
    for edge in scene['relations']:
        require(isinstance(edge,dict),'无效关系')
        start,end=field(edge,'start'),field(edge,'end')
        require({start,end}<=set(nodes),'未知关系端点')
        field(edge,'source')
        symbol=mark(edge)
        if 'label' in symbol:
            require(symbol['label'] in labels,'未登记作用词 '+symbol['label'])
        if edge['kind']=='transport':
            field(edge,'via')
            require(nodes[start]['where']!=nodes[end]['where'],'转运须注明不同的起止位置')
        pair=(start,end)
        require(pair not in seen,'同一方向关系重复或冲突，按条件拆分实例')
        reverse=seen.get((end,start))
        if reverse:
            require(not {edge['kind'],reverse} & {'unknown','coobserve','associate'},
                    '同一对实例中，无向相关、仅并列或方向未明与反向连接冲突。请先核条件和证据')
        seen[pair]=edge['kind']
        if edge['kind']=='bind':
            contacts.add(frozenset(pair))
    require(not gaps.intersection(contacts),'closer 要保留间隙，与接触或结合冲突。不同状态需拆开实例。')
    try:
        contrasts.prepare()
    except CycleError as exc:
        raise ValueError('同一特征的两态比较方向矛盾，核对比较对象与条件。') from exc
    if any('sequence' in c for c in scene.get('claims',{}).values()):
        for (a,b),kind in seen.items():
            if kind=='order':
                stages.add(b,a)
        try:
            stages.prepare()
        except CycleError as exc:
            raise ValueError('阶段先后矛盾。同一对象再次出现时请拆分实例。') from exc
    target_marks(scene)
    strand_lengths(scene)
    for key,c in scene.get('claims',{}).items():
        if 'contact' in c:
            a,b=c['contact']
            require(not {seen.get((a,b)),seen.get((b,a))} & {'coobserve','unknown'},
                    '接触要求与分开呈现的指令冲突 '+key)
        if 'links' not in c:
            continue
        links=c['links']
        require(isinstance(links,list) and links,'结论要求的连线列表为空 '+key)
        for ref in links:
            require(isinstance(ref,list) and len(ref)==3 and all(isinstance(v,str) for v in ref),
                    '请按 [起点, 作用, 终点] 登记 '+key)
            a,kind,b=ref
            require({a,b}<=set(c['anchors']) and seen.get((a,b))==kind
                    and kind not in ('unknown','coobserve'),
                    f'结论 {key} 缺少匹配的可见关系或端点 {a} / {kind} / {b}')
    return groups


def caption(scene):
    """Local evidence ledger, deliberately excluded from the tool prompt."""
    lines=[scene['message']]
    for key,c in scene.get('claims',{}).items():
        lines.append(f"{key}  {c['claim']}  ({', '.join(c['anchors'])})  [{c['source']}]")
        for prop in VIEW_FIELDS:
            if prop in c:
                lines.append(f"  {prop}  {', '.join(c[prop])}")
    for key,n in scene['entities'].items():
        lines.append(f"{key}  {n['where']}  [{n['source']}]")
    for key,tags in target_marks(scene).items():
        lines.append(f"{key}  marks: {', '.join(tags) or 'unmarked'}")
    for e in scene['relations']:
        action=e['kind']+(' '+e['mark'] if e['kind'] in ('modify','deposit') else '')
        if 'label' in mark(e):
            action+=f" ({e['label']})"
        for key in ('start_at','end_at'):
            if key in e:
                action+=f" [{key} {e[key]}]"
        lines.append(f"{e['start']} / {action} / {e['end']}  {e['evidence']}  [{e['source']}]")
    return '\n'.join(lines)+'\n'


def prompt(scene):
    """Direct a scene in visual language. Leave the local evidence ledger and IDs out of it."""
    nodes=scene['entities']
    counts=Counter(n.get('label') for n in nodes.values())
    def endpoint(key):
        row=nodes[key]
        label=row.get('label')
        if not label:
            return row['what']
        return label if counts[label]==1 else f"{label} ({row['where']})"
    lines=['Original qualitative scientific illustration for researchers. '+scene['canvas']]
    if 'revision' in scene:
        lines.append('Revise the supplied illustration. Preserve these specific strengths: '+
                     ' '.join(scene['revision']['preserve'].values()))
        lines.append('Make these visual corrections: '+' '.join(scene['revision']['improve'].values()))
    if 'focus' in scene:
        lines.append(scene['focus'])
    style=scene.get('style','BioRender')
    standard=DIAGRAM_STYLE.fullmatch(style)
    surfaces=surface_keys(scene)
    lines.extend([scene['composition'],LAYOUTS[scene['layout']]['prompt'],DIAGRAM_BRIEF if standard else style])
    if sum(nodes[k]['surface']=='cell' for k in surfaces)>1:
        lines.append('For matched views of one cell preserve the same organelle landmarks, relative orientation, '
                     'recognizable folds and color identity. Vary only the specified features. Keep a clear '
                     'gap between neighboring organelles. No random rearrangement or added organelles.')
    if scene['layout'] in ('paired','sequence') or any('sequence' in c for c in scene.get('claims',{}).values()):
        lines.append('Keep repeated landmarks at the same magnification and polarity. Give labels room by '
                     'adjusting spacing. A change of scale belongs in a separate, clearly located close-up. '
                     'Reserve distinct silhouettes for different molecular identities.')
    if strand_lengths(scene):
        lines.append('Use continuous strands for labeled RNA and DNA lengths. Let the labels give exact lengths. '
                     'Omit countable ticks, teeth, beads or rungs unless an exact nucleotide or base-pair count '
                     'is explicitly requested for that view. Keep endpoint examples grouped within their range.')
    if scene['layout']=='branches':
        lines.append('Keep the central fork near its targets. Use compact nodes and short paths in open space. '
                     'Keep arrows off the interiors of organs and organelles. Put opposing effects side by side. '
                     'Use modest type for the shared condition and leave room for distinct arrowheads and T bars.')
    if any(e['kind']=='fate' for e in scene['relations']):
        lines.append('Give the cell fate transition a labeled broad outline arrow. Use thinner arrows for molecular '
                     'effects. Keep each secreted signal between its own source and recipient.')
    if any(e['kind'] in ('activate','modify','regulate','required_for','inhibit') for e in scene['relations']):
        lines.append('Use simple distinct protein silhouettes where applicable. Avoid implied binding from '
                     'touching shapes. Show the recipient of every specified effect, even in a group.')
    tags=target_marks(scene)
    actions=[e for e in scene['relations'] if MARKS[e['kind']] in ('arrow','bar')]
    if tags or len(actions)>=3:
        lines.append('Use one path per specified relation. A layout instruction and the same connection below '
                     'describe ONE stroke. No second shortcut to the outcome. Keep clear air around every tip. '
                     'Reserve fine detail for key contacts.')
        if standard:
            lines.append('Reserve strong color for molecular identity and changed states. '
                         'Fit the whole composition inside a white margin of about 5% on each edge. '
                         'Keep all state-defining details. Reserve quiet space for labels along the contours.')
    targets={e['end'] for e in actions if e['kind']=='inhibit'}
    if any(e['end'] in targets and e['kind']=='activate' for e in actions):
        lines.append('Approach a shared readout from opposite sides. Face the arrowhead and flat stop inward '
                     'with a visible gap around the readout. Keep any convergence paths on the outside.')
    if tags:
        lines.append('Keep the same site order and protein silhouette across matched states. Show each tag '
                     'physically attached to its own host. A nearby free tag, a word or an incoming arrow is insufficient.')
        for key,values in tags.items():
            host=endpoint(key)
            if not values:
                lines.append(f'Leave {host} visibly unmarked. No cross or question mark.')
                continue
            detail=', '.join(v.replace('@',' at site ') for v in values)
            lines.append(f'On {host} show {detail}.')
            if any(e['start']==key and e['kind'] in ('modify','deposit') for e in actions):
                lines.append(f'Keep {host} visible as a distinct tagged intermediate before its outgoing paths. '
                             'Leave room on this molecule for its own tag, separate from the final substrates.')
    if not standard and 'lighting' in scene:
        lines.append(scene['lighting'])
    # Local claims and provenance stay in evidence.txt. Only explicit visual cues leave it.
    for c in scene.get('claims',{}).values():
        if 'sequence' in c:
            lines.append('Reading order: '+', then '.join(map(endpoint,c['sequence']))+
                         '. Show only these states. Order alone adds no arrows.')
        if 'together' in c:
            lines.append('Shared action: '+' and '.join(map(endpoint,c['together']))+
                         '. Show each contribution at the common outcome. Grouping adds no binding or separate causal arrows. '
                         'Avoid a rigid stoichiometric assembly. Use a common functional label for a collective effect.')
        if 'denser' in c:
            high,low=map(endpoint,c['denser'])
            lines.append(f'Local density: {high} visibly denser than {low}. Vary spacing of the same motifs at '
                         'matched scale. Keep sparse motifs visible. For redistribution alone, spread comparable '
                         'motifs over a wider field without implying loss. No opacity trick or abrupt cutoff.')
        if 'more_connected' in c:
            high,low=map(endpoint,c['more_connected'])
            lines.append(f'Network continuity: {high} has a connected path across several sites. In {low} '
                         'leave broad gaps between groups with fewer bridges. Preserve the components themselves.')
        if 'closer' in c:
            a,b,x,y=map(endpoint,c['closer'])
            lines.append(f'Keep a small visible gap between {a} and {b}. Place {x} and {y} far apart in the '
                         'other view at the same scale. Make the contrast clear without words. No binding or distances.')
        if 'contact' in c:
            a,b=map(endpoint,c['contact'])
            lines.append(f'Show a readable contact boundary between {a} and {b}. Make both contours visible at '
                         'the interface. A line, arrow or proximity alone cannot show this contact.')
        if 'cue' in c:
            lines.append(c['cue'])
    lines.append('')
    for key,row in nodes.items():
        label='Label '+json.dumps(row['label'],ensure_ascii=False)+'. ' if 'label' in row else ''
        count=f" Show exactly {row['count']} {row['unit']}. Count visually, no printed number." if 'count' in row else ''
        cue=' '+SURFACES[row['surface']] if key in surfaces else ''
        lines.append(f"{label}{row['what']} — {row['where']}."+count+cue)
    lines.append('\nUse only the connections specified below.' if scene['relations'] else
                 '\nIndependent observations. No connectors or arrows.')
    for edge in scene['relations']:
        m=mark(edge)
        a,b,tip=endpoint(m['start']),endpoint(m['end']),m['tip']
        if 'start_at' in m:
            a+=f" [start exactly at {m['start_at']}]"
        if 'end_at' in m:
            b+=f" [end exactly at {m['end_at']}]"
        if tip in ('none','question'):
            lines.append(f"Keep {a} and {b} visually separate. NO line or arrow between them or implied flow.")
            continue
        if tip in ('line','leader'):
            how='fine non-directional magnification leader' if tip=='leader' else 'undirected line'
            lines.append(f"{m['stroke']} {how} between {a} and {b}, no arrowheads.")
            continue
        kind=edge['kind']
        if kind in VERBAL_ACTIONS:
            label=json.dumps(edge['label'],ensure_ascii=False)
            lines.append(f"From {a} to {b}, draw a {m['stroke']} single arrow. Put {label} on this connector "
                         f"({VERBAL_ACTIONS[kind]}).")
            continue
        if kind=='order':
            lines.append(f"Time only: {a} before {b}. One thin light grey timeline spanning BOTH states, "
                         "a tick aligned under each center, no arrowhead. Never a short scale bar under one state.")
            continue
        if kind=='transport':
            lines.append(f"Move the same cargo from {a} to {b}. Preserve its shape and color. One uninterrupted "
                         f"{m['stroke']} curved path through {edge['via']}, with a single arrowhead at the arriving "
                         "cargo only. No stop or arrowhead on the boundary.")
            continue
        how='inhibitory line ending in a flat T bar at target, no arrowhead' if tip=='bar' else 'single arrow ending at target'
        meaning={'recruit':'promotes recruitment, not binding','support':'maintains the indicated structure or state',
                 'secrete':'release of the indicated signal by its source'}.get(kind,kind)
        if kind in ('modify','deposit'):
            meaning='substrate modification' if kind=='modify' else 'mark deposition'
            meaning+=f". This path accounts for the {edge['mark'].replace('@',' at site ')} already assigned to the target. No extra copy"
        qualifier=(' Put '+json.dumps(m['label'],ensure_ascii=False)+' on this connector.') if 'label' in m else ''
        lines.append(f"From {a} to {b}, draw a {m['stroke']} {how} ({meaning})."+qualifier)
    if scene['labels']:
        lines.append('Render only these exact strings, respecting case. Repeat only where assigned: '+
                     json.dumps(scene['labels'],ensure_ascii=False))
    else:
        lines.append('No lettering, numbers or pseudo-text anywhere. Reserve clean space for native labels.')
    lines.append('Keep the lettering and all endpoints crisp. No invented data, plots, micrographs, legend, title, logo, decorative frame or watermark.')
    return '\n'.join(lines)+'\n'


def build(scene,folder,baseline=None):
    groups=validate(scene)
    require(('revision' in scene)==(baseline is not None),'返修需同时提供 revision 和 --baseline 基准图')
    mode=scene['mode']
    files={'scene.json':pretty(scene),'evidence.txt':caption(scene),'objects.json':pretty(groups)}
    if mode!='editable':
        files['prompt.txt']=prompt(scene)
    manifest={'task':scene['task'],'mode':mode,'files':{},'render_authorized':False,'accepted':False}
    if baseline is not None:
        manifest['baseline_sha256']=inspect_image(baseline)['sha256']
    if mode in ('imagegen','both'):
        manifest['review_version']=4
        if strand_lengths(scene):
            manifest['check_lengths']=True
        if surface_keys(scene):
            manifest['check_surfaces']=True
    folder.mkdir(parents=True,exist_ok=False)
    for name,data in files.items():
        p=folder/name
        p.write_text(data,encoding='utf8')
        manifest['files'][name]=digest(p)
    (folder/'manifest.json').write_text(pretty(manifest),encoding='utf8')
    return manifest


def read_run(folder):
    manifest=json.loads((folder/'manifest.json').read_bytes())
    scene=json.loads((folder/'scene.json').read_bytes())
    groups=validate(scene)
    files={'scene.json','evidence.txt','objects.json'}
    if scene['mode']!='editable':
        files.add('prompt.txt')
    require(isinstance(manifest,dict) and manifest.get('mode')==scene['mode'] and manifest.get('task')==scene['task']
            and set(manifest['files'])==files and all(digest(folder/k)==manifest['files'][k] for k in files),
            '当前任务输入有变动，请另建版本并重新核对')
    require(json.loads((folder/'objects.json').read_bytes())==groups,'对象清单不一致')
    return scene


def svg_texts(root):
    labels=[''.join(t.itertext()).strip() for t in root.iterfind('.//{*}text')]
    for group in root.iterfind('.//{*}g'):
        lines=group.findall('{*}text')
        prefix=group.get('id','')+'-line-'
        if len(lines)>1 and all(t.get('id')==prefix+str(i) for i,t in enumerate(lines,1)):
            labels.append(re.sub(r'- ', '-', ' '.join(''.join(t.itertext()).strip() for t in lines)))
    return labels


def check_sources(folder,scene,validator=None,source_dir=None):
    """Reuse the installed strict validator, then independently check required native labels."""
    outputs=source_dir or folder
    svg,pptx=outputs/'figure.svg',outputs/'figure.pptx'
    require(svg.is_file(),'缺少 figure.svg，不能核查可编辑源')
    require(all(e.get('parts') for e in scene['entities'].values()),'先按可编辑模式列明部件')
    tool=Path(__file__).resolve().with_name('check_editable_groups.py')
    cmd=[sys.executable,str(tool),'--objects',str(folder/'objects.json'),'--svg',str(svg)]
    if pptx.exists():
        cmd+=['--pptx',str(pptx)]
    if validator:
        cmd+=['--cell-su7',str(validator)]
    r=subprocess.run(cmd,capture_output=True,text=True,timeout=90)
    require(r.returncode==0,r.stderr.strip() or r.stdout.strip())
    audit=json.loads(r.stdout)
    from check_editable_groups import slide_tree
    texts={'svg':svg_texts(ET.parse(svg).getroot())}
    if pptx.exists():
        slide=slide_tree(pptx,1)
        texts['pptx']=[''.join(t.text or '' for t in p.iterfind('.//{*}t')).strip()
                       for p in slide.iterfind('.//{*}p')]
        for group in slide.iterfind('.//{*}grpSp'):
            key=group.find('{*}nvGrpSpPr/{*}cNvPr').get('name','')
            lines=group.findall('{*}sp')
            if len(lines)>1 and all(t.find('{*}nvSpPr/{*}cNvPr').get('name')==key+'-line-'+str(i)
                                    for i,t in enumerate(lines,1)):
                label=' '.join(''.join(p.itertext()).strip() for t in lines for p in t.iterfind('.//{*}t'))
                texts['pptx'].append(label.replace('- ','-'))
        audit['pptx_sha256']=digest(pptx)
    for kind,labels in texts.items():
        missed=Counter(scene['labels'])-Counter(labels)
        require(not missed,kind+' 缺可编辑文字 '+str(sorted(missed)))
    return dict(**audit,required_text_present=True,interaction_tested=False,
                reference_fidelity='not_checked',recognition_verified=False)


def status(root,check=False,validator=None):
    """Read standard run folders without following unrelated manifests or changing any history."""
    require(root.is_dir(),'找不到任务目录')
    root=root.resolve()
    folders=[root] if (root/'scene.json').is_file() else sorted(
        f.parent for f in root.glob('*/scene.json') if not f.parent.is_symlink())
    runs=[]
    for folder in folders:
        row=dict(folder=folder.name)
        try:
            scene=read_run(folder)
            row.update(task=scene['task'],mode=scene['mode'],layout=scene['layout'])
            image=folder/'figure.png'
            form=folder/'observations.json'
            outputs=folder
            if (folder/'conversion'/'source.json').is_file():
                from mechanism_conversion import conversion_status
                row['conversion']=conversion_status(folder/'conversion',image if image.is_file() else None)
                if row['conversion']['status']=='needs_review':
                    outputs=folder/'conversion'
            row['source_files']=[str((outputs/name).relative_to(folder)) for name in ('figure.svg','figure.pptx','figure.drawio') if (outputs/name).is_file()]
            if scene['mode'] in ('both','editable') or 'conversion' in row:
                row['editable']='files_present' if row['source_files'] else 'pending'
            if row['source_files'] and image.is_file() and 'conversion' not in row:
                row['conversion']={'status':'no_conversion_record','recognition_verified':False,'accepted':False}
            row['status']='source_present' if row['source_files'] else 'prepared'
            if check and (outputs/'figure.svg').is_file():
                row['object_audit']=check_sources(folder,scene,validator,outputs)
            elif check and row['source_files']:
                row['object_audit']={'status':'not_checked','reason':'需要 SVG 校验源或对应编辑器实测'}
            if form.is_file() and image.is_file():
                answers=json.loads(form.read_bytes())
                if answers.get('issues') is None:
                    require(answers.get('manifest')==digest(folder/'manifest.json') and
                            answers.get('image',{}).get('sha256')==digest(image),'待核图像或场景已变化')
                    row['status']='pending_inspection'
                else:
                    result=compare(folder,image,answers)
                    row['status']=result['status']
                    if result.get('claim_counts'):
                        row['claim_counts']=result['claim_counts']
                    if result['readback']:
                        row['readback']=result['readback']
            elif image.is_file():
                row['status']='pending_inspection'
            elif form.is_file():
                row['status']='missing_image'
        except (ValueError,OSError,KeyError,TypeError,AttributeError,ET.ParseError,subprocess.TimeoutExpired) as exc:
            row.update(status='check_files',detail=str(exc))
        runs.append(row)
    return dict(runs=runs,accepted=False)


def inspection(folder,path):
    scene=read_run(folder)
    require(scene['mode'] not in ('prompt','editable'),'此模式不生成 ImageGen 图')
    form=dict(manifest=digest(folder/'manifest.json'),image=inspect_image(path),
              labels=[],locations={k:None for k in scene['entities']},connectors=[],
              checks={k:None for k in CHECKS},issues=None)
    manifest=json.loads((folder/'manifest.json').read_bytes())
    version=manifest.get('review_version')
    if 'revision' in scene:
        form['baseline_sha256']=field(manifest,'baseline_sha256')
        form['comparison']={k:dict(ok=None,seen='') for k in revision_keys(scene)}
    if manifest.get('check_lengths'):
        form['lengths']=dict.fromkeys(strand_lengths(scene))
    if manifest.get('check_surfaces'):
        form['surfaces']={k:dict(ok=None,seen='') for k in surface_keys(scene)}
    if version in (2,3,4):
        form['readback']={k:dict(ok=None,seen='') for k in ('meaning','appearance')}
    if version in (3,4) and (tags:=target_marks(scene)):
        form['marks']=dict.fromkeys(tags)
    if scene.get('claims'):
        form['claims']={k:dict(verdict=None,seen='') for k in scene['claims']}
        if version==4:
            form['review_version']=version
            for k,c in scene['claims'].items():
                form['claims'][k].update(dict.fromkeys(prop for prop in VIEW_FIELDS if prop in c))
    counted={k:None for k,n in scene['entities'].items() if 'count' in n}
    if counted:
        form['counts']=counted
    return form


def readback_ok(note):
    return (isinstance(note,dict) and note.get('ok') is True
            and isinstance(note.get('seen'),str) and bool(note['seen'].strip()))


def compare(folder,path,observed):
    expected=inspection(folder,path)
    scene=read_run(folder)
    require(isinstance(observed,dict) and expected['manifest']==observed.get('manifest') and expected['image']==observed.get('image'),
            '审图记录不属于当前图或任务')
    errors=[]
    visible=set(names(observed.get('labels'),'labels'))
    if visible!=set(scene['labels']):
        errors.append('标签漏写、多写或拼写不符')
    for key in ['locations','checks']:
        values=observed.get(key)
        require(isinstance(values,dict) and set(values)==set(expected[key]),'审图记录缺项 '+key)
        errors.extend(key+' '+k for k,v in values.items() if v is not True)
    def signature(c):
        keys={'start','end','tip','stroke'}
        require(isinstance(c,dict) and keys<=set(c)<=keys|{'label','start_at','end_at'},'连接记录字段错误')
        a,b,tip,stroke=[field(c,k) for k in ('start','end','tip','stroke')]
        if tip in ('line','leader'):
            a,b=sorted([a,b])
        return (a,b,tip,stroke)+tuple(k+'='+field(c,k) for k in ('label','start_at','end_at') if k in c)
    by_link={(e['start'],e['kind'],e['end']):signature(mark(e)) for e in scene['relations']
             if e['kind'] not in ('unknown','coobserve')}
    target=Counter(by_link.values())
    require(isinstance(observed.get('connectors'),list),'需逐条回读可见连接')
    actual=Counter(signature(c) for c in observed['connectors'])
    for why,diff in [('缺少',target-actual),('多出',actual-target)]:
        errors.extend(why+' '+' / '.join(edge) for edge in diff.elements())
    errors.extend(names(observed.get('issues'),'issues'))
    review={}
    if 'readback' in expected:
        notes=observed.get('readback')
        for key in expected['readback']:
            note=notes.get(key) if isinstance(notes,dict) else None
            review[key]=readback_ok(note)
            if not review[key]:
                errors.append('readback '+key+' 未通过或缺少观察记录')
    if 'comparison' in expected and (observed.get('baseline_sha256')!=expected['baseline_sha256']
                                    or expected['image']['sha256']==expected['baseline_sha256']):
        errors.append('基准图不匹配或返修图与基准图相同')
        review['appearance']=False
    for section,label in (('surfaces','surface'),('comparison','comparison')):
        if section not in expected:
            continue
        notes=observed.get(section)
        if not isinstance(notes,dict) or set(notes)!=set(expected[section]):
            errors.append('逐实例回读 '+label+'，检查缺项或额外记录')
            review['appearance']=False
        for key in expected[section]:
            if not readback_ok(notes.get(key) if isinstance(notes,dict) else None):
                errors.append(label+' '+key+' 未通过或缺少观察记录')
                review['appearance']=False
    bad_marks=set()
    if 'marks' in expected:
        seen=observed.get('marks')
        if not isinstance(seen,dict):
            seen={}
        if set(seen)!=set(expected['marks']):
            errors.append('需按实例回读全部标记及位点')
        for key,wanted in target_marks(scene).items():
            values=seen.get(key)
            if (not isinstance(values,list) or not all(isinstance(t,str) for t in values)
                    or Counter(values)!=Counter(wanted)):
                bad_marks.add(key)
                errors.append(f'{key} 标记或位点实看 {values}，要求 {wanted}')
    bad_lengths=set()
    if 'lengths' in expected:
        lengths=observed.get('lengths')
        if not isinstance(lengths,dict):
            lengths={}
        if set(lengths)!=set(expected['lengths']):
            errors.append('逐状态核对长度及可数符号')
        for k,(low,high,count) in strand_lengths(scene).items():
            value=lengths.get(k)
            if value=='continuous' and count is None:
                continue
            if type(value) is not int or not low<=value<=high or (count is not None and value!=count):
                bad_lengths.add(k)
                errors.append(f'{k} 实看 {value} 与长度标签或指定数量不符')
    counts=Counter()
    if 'counts' in expected:
        seen=observed.get('counts')
        if not isinstance(seen,dict) or set(seen)!=set(expected['counts']):
            errors.append('需逐图回读指定结构数量')
        else:
            for key,n in seen.items():
                node=scene['entities'][key]
                if type(n) is not int or n!=node['count']:
                    errors.append(f"{key} {node['unit']} 实看 {n}，要求 {node['count']}")
    if 'claims' in expected:
        actual_claims=observed.get('claims')
        if not isinstance(actual_claims,dict):
            actual_claims={}
        if set(actual_claims)!=set(expected['claims']):
            errors.append('结论回读缺项或含未预设的结论')
        for key in expected['claims']:
            row=actual_claims.get(key)
            verdict=row.get('verdict') if isinstance(row,dict) else None
            if (verdict not in ('clear','partial','wrong','missing') or
                    not isinstance(row.get('seen'),str) or not row['seen'].strip()):
                verdict='unchecked'
            if verdict=='clear':
                claim=scene['claims'][key]
                if expected.get('review_version')==4:
                    if bad_lengths.intersection(claim['anchors']):
                        verdict='unchecked'
                        errors.append('结论中的链长待核 '+key)
                    misplaced=[k for k in claim['anchors'] if observed['locations'][k] is not True]
                    if misplaced:
                        verdict='unchecked'
                        errors.append('结论的实体位置待核 '+key+' / '+', '.join(misplaced))
                    for prop in VIEW_FIELDS:
                        if prop not in claim:
                            continue
                        values=row.get(prop)
                        if not view_matches(prop,values,claim[prop]):
                            verdict='unchecked'
                            errors.append(f'结论 {key} 的 {prop} 回读与画面要求不符')
                missing=[k for k in claim['anchors'] if 'label' in scene['entities'][k]
                         and scene['entities'][k]['label'] not in visible]
                if missing:
                    verdict='unchecked'
                    errors.append('结论缺少对应文字 '+key+' / '+', '.join(missing))
                affected=bad_marks.intersection(claim['anchors'])
                if affected:
                    verdict='unchecked'
                    errors.append('结论锚点的标记待核 '+key+' / '+', '.join(sorted(affected)))
                for link in claim.get('links',[]):
                    sig=by_link[tuple(link)]
                    if actual[sig]!=target[sig]:
                        verdict='unchecked'
                        errors.append('结论与实际连线不一致 '+key+' '+' / '.join(link))
            counts[verdict]+=1
            if verdict!='clear':
                errors.append(f'claim {key} {verdict}')
    return dict(status='revise' if errors else 'matches_recorded_observations',errors=errors,claim_counts=dict(counts),
                readback=review,image_sha256=expected['image']['sha256'],automated_pixel_semantics=False,accepted=False)


def main():
    cli=argparse.ArgumentParser(description=__doc__)
    commands=cli.add_subparsers(dest='cmd',required=True)
    p=commands.add_parser('plan',help='Suggest composition and verified local references')
    p.add_argument('--request',required=True)
    p.add_argument('--mode',choices=MODES)
    p.add_argument('--case-id')
    p.add_argument('--layout',choices=LAYOUTS)
    p.add_argument('--reference-image',type=Path,action='append',default=[])
    p.add_argument('--no-search',action='store_true')
    from mechanism_conversion import add_command,convert
    add_command(commands)
    b=commands.add_parser('build',help='Validate a scene and write a fresh host handoff')
    b.add_argument('scene',type=Path)
    b.add_argument('--output',type=Path,required=True)
    b.add_argument('--baseline',type=Path,help='Bind the locally chosen reference image for a revision')
    s=commands.add_parser('status',help='Read one run or all immediate run folders for a task')
    s.add_argument('folder',type=Path)
    s.add_argument('--check-objects',action='store_true',help='Verify source groups, planned parts and native labels')
    s.add_argument('--cell-su7',type=Path,help='Explicitly trusted local cell_su7 validator')
    for action in ('inspect','review'):
        p=commands.add_parser(action)
        p.add_argument('folder',type=Path)
        p.add_argument('--image',type=Path,help='Defaults to RUN/figure.png')
        p.add_argument('--observations',type=Path,help='Defaults to RUN/observations.json')
    args=cli.parse_args()
    try:
        if args.cmd in ('inspect','review'):
            args.image=args.image or args.folder/'figure.png'
            args.observations=args.observations or args.folder/'observations.json'
        if args.cmd=='plan':
            result=plan(args.request,args.case_id,args.reference_image,args.no_search,args.layout,args.mode)
        elif args.cmd=='convert':
            src=args.source.resolve()
            expected_labels=None
            if src.name=='figure.png' and (src.parent/'scene.json').is_file() and (src.parent/'manifest.json').is_file():
                scene=read_run(src.parent)
                if scene['mode'] in ('both','imagegen'):
                    form=src.parent/'observations.json'
                    answers=json.loads(form.read_bytes()) if form.is_file() else None
                    require(answers and compare(src.parent,src,answers)['status']=='matches_recorded_observations',
                            '转换前先核对本次生成图，禁止用未检查的底稿或旧 SVG 代替')
                    expected_labels=answers['labels']
            result=convert(args,expected_labels)
        elif args.cmd=='build':
            result=build(json.loads(args.scene.read_bytes()),args.output,baseline=args.baseline)
        elif args.cmd=='status':
            result=status(args.folder,args.check_objects,args.cell_su7)
        elif args.cmd=='inspect':
            result=inspection(args.folder,args.image)
            with args.observations.open('x',encoding='utf8') as f:
                f.write(pretty(result))
            from color_history import remember_render
            task=read_run(args.folder)['task']
            result['candidate_ids']=remember_render(FAMILY,task,args.image,{})
        else:
            result=compare(args.folder,args.image,json.loads(args.observations.read_bytes()))
        print(pretty(result),end='')
        return int(result.get('status')=='revise' or any(r['status']=='check_files' for r in result.get('runs',[])))
    except (OSError,ValueError,KeyError,ImportError,TypeError,ET.ParseError) as exc:
        cli.error(str(exc))


if __name__=='__main__':
    raise SystemExit(main())
