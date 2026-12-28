"""Training-only paraphrases. Synthetic requests describe encodings, never evidence or votes."""
QUERIES = {
    'bars': '按通路比较计数|每个组织检出的个数|按频数排序画横条|各组柱状比较|ranked bar counts',
    'circular': '环状多层注释|画弦图展示类别的关联|环形布局分轨显示|染色体圈图|circular tracks',
    'clinical': '按风险组看生存概率|随访删失和风险表|展示生存曲线|Kaplan Meier|survival curves',
    'composition': '各组相对丰度合为百分百|相对占比堆叠|细胞比例加起来是百分之百|每组菌群构成|compare proportions by sample',
    'correlation': '相关系数矩阵|两两相关强度与方向|相关性矩阵用颜色|变量间相关系数|correlogram',
    'curve': '拟合剂量反应曲线|受试者工作特征曲线|精确率与召回率|ROC曲线|response curve',
    'difference': '差异基因的倍数和显著性|火山图|横轴logFC纵轴负对数FDR|上下调火山散点|differential volcano',
    'distribution': '看处理组各个观测的分布|小提琴叠散点|箱线图叠加原始点|中位数四分位距|compare group spread',
    'flow': '桑基图|河流图|追踪已配对的类别流向|阶段之间用流带对应|alluvial transitions',
    'genome': '染色体区间上的注释|基因组共线性|外显子与基因结构|基因位置和覆盖轨道|chromosomal intervals',
    'heatmap': '行是基因列是样本用颜色表示表达|聚类热图|标准化表达矩阵|按样品列对齐色块|expression heatmap',
    'maps': '标出各地采样位置|经纬度地图|地理分布|标本采集地点|geographic sampling sites',
    'multi': '主图和边图拼版|多个面板排版|把几张图拼成一组|组合多个子图|multi panel layout',
    'network': '基因间共表达网络|节点和边按权重显示|互作关系网络|细胞之间的加权连接|interaction network',
    'scatter': 'UMAP|单细胞降维点云|PCA|投影前两个主成分|两列数值的散点图|scatter embedding',
    'sets': '多个集合的交集|共有和特有基因|韦恩图|UpSet|overlapping sets',
    'time': '观察各组时间变化趋势|按访视画个体轨迹|折线显示时间序列|多个时间点的变化|longitudinal trend',
    'tree': '系统发育树|分支支持率和物种名|画亲缘关系树|树尖物种添加注释|phylogenetic tree',
}


def requests():
    for label, phrases in QUERIES.items():
        for phrase in phrases.split('|'):
            yield phrase, label
            yield '想看'+phrase+'，按数据选图', label


def edits():
    fixes = {'repair_layout':['把说明文字间隔加大','字挤在一起，调整图例间距','缩小图例键','标签压住刻度了','检查面板留白'],
             'repair_color':['不同组的颜色太接近了','返修配色和描边','调一调色彩，区分不开','换个色系','把主图和图例都加上外描边'],
             'audit_statistics':['重新检查显著性','有统计依据才能加星','校正的P值有问题','复核检验方向','改一下统计结果']}
    for target, requests_ in fixes.items():
        for text in requests_:
            for cols in ([],['group','number'],['subject','condition','estimate','error']):
                stat = target=='audit_statistics'
                yield dict(stage='revision',request=text,data={'columns':cols}), (
                    'inspect_change','defer_analysis' if stat else 'preserve','hold' if stat else 'rebuild',target)


# Second training pass. Short, ordinary descriptions of an encoding or the question
# it addresses, written after the first diagnostic run. No evaluation prompts are read.
DESCRIPTIONS = {
    'time':'时间点|折线图|小时|每周一次|温度随时间|采样日期|时间趋势|按月份连线|逐日变化|观察生长过程|缺测要断开|多次访视|连续监测',
    'flow':'流向|流带|分流|去向|从来源到终点|带宽表示人数|多阶段转换|宽度和数量成正比|入组退出',
    'sets':'交集|重叠名单|共有|特有|独有|共同命中|几个集合|并集|多个清单的交叉|差集',
    'circular':'径向布局|雷达图|围成一圈|各个方向的指标轴|同心圆|蛛网图|从圆心向外|环状|多边形',
    'composition':'树图面积|矩形面积占比|各自所占|分层矩形|相对构成|成分组成|各类比例|分类百分比|堆叠柱|丰度占比',
    'multi':'多图拼接|左右两图|三个面板|拼在一起|共用图例|并排组合|上图下图|主图边图|拼成一张大图',
    'bars':'横向条形|并列柱子|柱图|柱状|柱高|分组柱|并排的柱|每个类别的总数|降序排列横条',
    'distribution':'提琴图|小提琴|箱线|箱须|密度形状|样本分布|散点加箱型|分位数|雨云图|蜂群图',
    'maps':'地理区域|各省|分区设色|各县|行政区边界|地理位置|地图|经度纬度|采样点位|海域',
    'scatter':'UMAP降维|二维点云|每个点是一个样本|前两个主成分|横纵轴两个变量|PCA散点|两个连续变量之间',
    'heatmap':'矩阵色块|表达量热图|基因和细胞矩阵|逐行标准化|格子颜色|行列聚类|矩阵热图',
    'tree':'物种树|进化树|树枝末端|树状分支|树形图|祖先节点|聚类树|分叉树',
    'correlation':'相关性矩阵|两两相关|相关系数|正负相关|相关热图|Pearson矩阵|Spearman矩阵',
    'network':'网络关系|节点连接|边的粗细|调控网络|节点度数|互作网络|连边的权重',
    'difference':'差异分析图|火山图|效应和显著性|倍数变化和校正值|上下调基因|logFC和FDR',
    'genome':'染色体|基因组位置|外显子结构|共线性|基因组轨道|基因区域|基因组区段',
    'clinical':'生存曲线|生存概率|风险人数|删失标记|随访生存|无进展时间|累计生存',
    'curve':'受试者曲线|ROC|AUC|真阳性率|灵敏度和特异度|剂量反应|浓度响应曲线',
}


def variations():
    for label,phrases in DESCRIPTIONS.items():
        for word in phrases.split('|'):
            yield word,label
            yield '根据表里的数据比较'+word+'，该用什么图',label


def practice():
    for group,unit,value in [('condition','subject','value'),('treatment','replicate','readout'),
                              ('arm','sample_id','score'),('cohort','rep','response')]:
        cols = [group,unit,value]
        for sampling in ('independent','repeated'):
            for text in ('需要制定显著性检验方案','计算效应量和多重校正','如何检验差异','我要做组间统计比较'):
                yield dict(request=text,group=[group],unit=unit,value=value,sampling=sampling,data={'columns':cols}), (
                    'check_statistics','plan_inference','hold','audit_statistics')
        for text in ('调整颜色对齐','分组用色不一致','修改图例颜色','色彩难分辨','调低饱和度'):
            yield dict(request=text,stage='revision',review_issues=['颜色映射不一致'],data={'columns':cols}), (
                'inspect_change','preserve','rebuild','repair_color')
        for text in ('检查导出的成品','打开PDF和PNG核对','确认最终版是否超出画布'):
            yield dict(request=text,stage='revision',data={'columns':cols}),(
                'inspect_change','preserve','inspect_outputs','final_check')
        for effect,sig in (('log2FoldChange','qvalue'),('logFC','padj'),('effect','FDR')):
            for text in ('核对校正值再绘制火山图','根据已确认的差异统计结果画火山图','读已有结果做火山图'):
                yield dict(request=text,family='enrichment',data={'columns':[group,effect,sig]}),(
                    'check_statistics','existing_results','prepare','audit_statistics')
            for text in ('确认一下比较方向和校正结果','要先核实统计来源','检查差异表的校正'):
                yield dict(request=text,family='enrichment',data={'columns':[group,effect,sig]}),(
                    'check_statistics','defer_analysis','hold','audit_statistics')


# A scene is a set of compatible *questions*, not measurements or an assertion
# that the underlying keys are present. Rotate the lead view and match each
# composite to a request for just that view, holding the research topic fixed.
SCENES = (
    (('tree', '银鲳及近缘物种的系统发育树', 'pomfret species tree'),
     ('genome', '染色体共线性带图', 'chromosomal synteny ribbons'),
     ('heatmap', '直系同源家族拷贝数热图', 'orthogroup copy number heatmap'),
     ('bars', '各支系扩张和收缩家族数柱图', 'bar counts of family gains and losses')),
    (('genome', '比较基因组的局部共线性连线', 'local collinearity links between assemblies'),
     ('circular', '基因组密度与重复序列圈图', 'circular tracks of repeat and gene density'),
     ('tree', '带分化时间的物种树', 'dated phylogeny'),
     ('distribution', '同源基因对的 Ks 分布', 'Ks density of homologous pairs')),
    (('sets', '泛基因组共有和特有基因的 UpSet 图', 'UpSet of shared and private genes'),
     ('curve', '基因家族累积曲线', 'gene family accumulation curve'),
     ('composition', '核心与可变基因占比堆叠柱', 'stacked proportions of core and accessory genes'),
     ('heatmap', '多套组装的存在缺失矩阵热图', 'presence absence matrix across genomes')),
    (('genome', '嗅觉受体基因簇的染色体定位图', 'chromosome map of receptor loci'),
     ('tree', '受体亚家族进化树', 'receptor subfamily tree'),
     ('bars', '逐物种的基因数分组条形图', 'grouped bar chart of species counts'),
     ('heatmap', '受体在各组织的表达热图', 'receptor expression heatmap by tissue')),
    (('maps', '群体采样地点地图', 'population sampling map'),
     ('scatter', '按群体上色的 PCA 散点图', 'PCA scatter by population'),
     ('composition', '祖源比例堆叠图', 'stacked ancestry proportions'),
     ('genome', '染色体分窗的分化轨道', 'genome differentiation tracks')),
    (('scatter', '单细胞 UMAP 降维图', 'single cell UMAP embedding'),
     ('composition', '每个样本的细胞类型占比', 'cell type fractions per sample'),
     ('heatmap', '标记基因表达热图', 'marker expression heatmap'),
     ('network', '细胞群通讯网络', 'cell communication network')),
    (('difference', '差异表达火山图', 'differential expression volcano plot'),
     ('sets', '两种处理共有基因的韦恩图', 'Venn diagram of shared genes'),
     ('bars', '通路计数条形图', 'bar chart of pathway counts'),
     ('heatmap', '差异基因聚类热图', 'clustered heatmap of selected genes')),
    (('composition', '菌群组成堆叠图', 'stacked microbial composition'),
     ('correlation', '菌属和代谢物的相关系数矩阵', 'genus metabolite correlation matrix'),
     ('network', '加权共现网络', 'weighted cooccurrence network'),
     ('distribution', '样本多样性箱线图', 'boxplots of sample diversity')),
    (('time', '按个体连接的时间轨迹', 'longitudinal trajectories by subject'),
     ('distribution', '终点测量的小提琴图', 'violin plot of endpoint values'),
     ('scatter', '基线和终点的散点图', 'baseline versus endpoint scatterplot'),
     ('bars', '各访视的有效样本数横条', 'horizontal bars of visit counts')),
    (('clinical', '含删失标记的生存曲线', 'survival curves with censoring marks'),
     ('flow', '各阶段人数流向桑基图', 'Sankey flow of participant counts'),
     ('curve', '模型区分度的 ROC 曲线', 'ROC curve of discrimination'),
     ('distribution', '分层风险得分箱线图', 'boxplot of stratified risk scores')),
)

BRIEFS = (
    (('左侧放{a}，右边排{b}和{c}，整合为一张主图', '这次单独出{a}，别拼在一起'),
     ('{a}和{b}拼成一版，按标签对齐，色阶各自保留', '只画{a}，按标签对齐，不需要拼版'),
     ('A 是{a}，B 是{b}，C 是{c}，D 是{d}', '只做图版里的 A 面板，{a}'),
     ('{a}、{b}、{c}，用一张图把三个结果串起来', '先只给我一张{a}，别的先放一放'),
     ('以{a}为主，旁边加{b}，下面是{c}', '这一张{a}里加个图例，下面留出单位'),
     ('帮我做组图，{a} + {b} + {c} + {d}', '不要组图，只用{a}'),
     ('把{a}跟{b}放一起，上下排，统一样本配色', '照着上一版配色画{a}，不用加其他图'),
     ('主图分成几个面板，包括{a}、{b}、{c}', '主图只保留{a}，其余面板不要'),
     ('{a}配上{b}，再把{c}和{d}放到同一页', '在同一个坐标系中画{a}，多组共用图例'),
     ('{a}和{b}左右并排，每张保留自己的轴', '{a}，各组并排放，一个坐标轴就够了'),
     ('{a}、{b}和{c}都要看，怎么做成组合图', '这组数据只想看{a}，怎么做'),
     ('上面是{a}，下一排是{b}与{c}，统一排版', '{a}，图例放在上面，下面标好组名')),
    (('combine {a} and {b} into a composite figure', 'just the {a} this time'),
     ('{a} on the left, {b} and {c} on the right', '{a} with the legend on the right'),
     ('put {a}, {b} and {c} together on one page', 'one {a} only, keep the groups together'),
     ('panel A: {a}, panel B: {b}, panel C: {c}', 'only panel A of the plate, the {a}'),
     ('make a multi-panel layout of {a} plus {b}', 'no multi-panel layout, just {a}'),
     ('arrange {a} above {b} and {c} below both', '{a} with group labels below the axis'),
     ('{a} next to {b} in the same figure', 'show all groups in the same {a}'),
     ('show {a}, {b}, {c} and {d} side by side', 'one {a} comparing groups side by side'),
     ('{a} + {b} + {c}, share colors across panels', 'single {a} with colors shared across groups'),
     ('assemble {a} and {b} as a two part plate', 'show the {a} alone, no extra panels'),
     ('integrate {a} alongside {b} in one overview', 'focus on the {a} alone'),
     ('use {a} as main plot and {b} as companion panel', 'keep only {a} as the main plot')),
)

# Rich annotation, multiple groups and several tracks can still belong to
# one view. Include these hard negatives alongside the composition requests.
LAYERS = {
    'tree': ('树枝标支持率，树尖补物种名和科名', 'phylogeny with support labels and colored tips'),
    'genome': ('共线性图内标出倒位区间和直系同源连线', 'a synteny diagram with inverted blocks highlighted'),
    'heatmap': ('行聚类树和样本注释都挂在表达矩阵边缘', 'a heatmap with a column dendrogram and row annotations'),
    'bars': ('同一类别的处理和对照柱子并排，加误差线', 'treatment and control bars side by side with error bars'),
    'circular': ('用圈图按轨道展示染色体长度、GC 和基因密度', 'a Circos plot with chromosome ideograms and GC tracks'),
    'distribution': ('小提琴里放窄箱线，叠独立散点', 'boxplots and raw points inside each violin'),
    'sets': ('韦恩图每个交集区域都标出计数', 'label set sizes and intersections on a Venn diagram'),
    'composition': ('菌群相对丰度堆叠柱按来源分组并排', 'a stacked bar plot with sample groups side by side'),
    'time': ('多组时间趋势折线叠个体观测点', 'lines connect the visits of each subject over time'),
    'difference': ('火山图标效应量和校正阈值，再引出重点标签', 'volcano points with vertical and horizontal thresholds'),
    'scatter': ('每组 PCA 散点上标出质心和样本编号', 'show group centroids and labels on the PCA projection'),
    'correlation': ('两组变量间的相关热图，颜色表示相关系数', 'a correlogram of pairwise correlations using signed colors'),
    'network': ('网络图按模块标颜色，节点大小看度数', 'map node degree and edge weights in a network'),
    'flow': ('桑基图带宽对应各阶段人数，分支加注释', 'show stage totals on the Sankey flow diagram'),
    'maps': ('地图叠加经纬度采样点，区分海区', 'locations and sampling sites on a geographic map'),
    'clinical': ('生存曲线下方加风险人数，标明删失', 'Kaplan Meier curves with numbers at risk and censoring'),
    'curve': ('ROC 曲线叠对角参考线，图例标 AUC', 'ROC curves for all models over a common reference line'),
}


def compositions():
    for label,(zh,en) in LAYERS.items():
        for qualifier in ('', '只需一张图，', '同一张图里，'):
            yield qualifier+zh, label
        for qualifier in ('', 'within one plot, ', 'use a single view for '):
            yield qualifier+en, label
    for scene in SCENES:
        for i, (label, _, _) in enumerate(scene):
            views = scene[i:] + scene[:i]
            for lang, templates in enumerate(BRIEFS, 1):
                parts = {key: view[lang] for key, view in zip('abcd', views)}
                # Controls use the same reference words without a secondary view.
                for multi, single in templates:
                    yield multi.format(**parts), 'multi'
                    yield single.format(**parts), label
                yield parts['a'], label
    # A topic alone should not force a simple chart; a request for one subset
    # of an existing layout should not be routed back to the entire layout.
    for _, *views in SCENES:
        first, second, third = views
        for zh, en in (
            ('把{0}跟其他几张合起来做一版', 'assemble a plate around the {0}'),
            ('{0}，{1}，还要{2}，放到一起看', 'show {0}, {1} and {2} together'),
            ('{0} + {1}', '{0} and {1}, in two panels'),
            ('{0}做大图中间的面板，其他几张分布在两边', 'center the figure on {0}, flank it with supporting panels'),
        ):
            yield zh.format(first[1],second[1],third[1]), 'multi'
            yield en.format(first[2],second[2],third[2]), 'multi'
        yield f'把{first[1]}单独摘出来，旁边的{second[1]}先不画', first[0]
        yield f'only show {first[2]}, leave out the {second[2]}', first[0]
    for zh,en in (('比较基因组','comparative genomics'), ('银鲳泛基因组','pan genome'),
                  ('演化和分化时间','evolutionary history'), ('种群结构','population structure'),
                  ('受体鉴定','receptor survey'), ('发育时序','developmental time course'),
                  ('多组学','multi omics'), ('免疫细胞','immune cell study')):
        for form in ('给我做一套{}的组图', '{}这块用多面板展示', '{}的几张结果拼成一幅',
                     '整合{}的主要发现做一张组合图', '复杂一些的{}组图，分上下两排'):
            yield form.format(zh), 'multi'
        for form in ('assemble a {} plate', 'multiple panels covering {}',
                     'a composite overview of {}', 'plan a multi panel figure for {}'):
            yield form.format(en), 'multi'
    for a,b in (('亲缘关系','基因家族变化'), ('组装完整性','保守区段'), ('物种差异','局部结构'),
                ('细胞组成','标记基因'), ('采样分布','遗传距离'), ('全局结果','局部放大')):
        yield f'上方展示{a}，底下看{b}', 'multi'
        yield f'左边讲{a}，右半边留给{b}', 'multi'
        yield f'{a}与{b}分成两幅画在同一页', 'multi'


def gallery_views(title, label):
    """Two independent panels of the same type vs one. Train-only card titles."""
    if label=='multi':
        return
    zh, en = title.get('zh'), title.get('en')
    if zh:
        yield f'要两张独立的{zh}，拼版时统一字和边距', 'multi'
        yield f'从主图提取一张{zh}，面板外的内容都不画', label
    if en:
        yield f'put both {en} figures into a shared layout, each on its own axes', 'multi'
        yield f'only the {en} from this panel, keep the original axes', label


def panel_workflow():
    """The same arrangement requires different steps with different evidence."""
    for scene in SCENES:
        for lang, templates in enumerate(BRIEFS, 1):
            parts = {key: view[lang] for key, view in zip('abcd', scene)}
            for multi, _ in templates[:4]:
                ctx = dict(request=multi.format(**parts), family='multipanel')
                yield ctx, ('obtain_data','defer_analysis','hold','audit_inputs')
                if any(row[0]=='difference' for row in scene):
                    continue  # effects need a separately verified contrast and adjusted results
                supplied = dict(ctx, data=dict(columns=['panel_questions','shared_semantics','source_files']))
                yield supplied, ('check_roles','layers','prepare','final_check')
                yield dict(supplied, case_id=True), ('check_reference','layers','prepare','final_check')
                yield dict(supplied, design={'status':'needs_context'}), (
                    'resolve_units','defer_analysis','hold','audit_inputs')
    for question in ('组图里加上每次访视的响应和终点分布', '把个体趋势和组间分布放到一张图里',
                     'pair the time course with endpoint boxplots', 'show visits next to the group distribution'):
        for group, unit, time, value in [('condition','subject','week','readout'), ('site','animal','day','score')]:
            for sampling, target in [('independent','independent_visits'),('repeated','unit_trajectories'),
                                     ('summary','summary_only')]:
                summary = sampling=='summary'
                ctx = dict(request=question, family='multipanel', group=[group], time=time, value=value,
                           sampling=sampling, unit=None if summary else unit,
                           data={'columns':[group,time,value] + ([] if summary else [unit])})
                yield ctx, ('map_units',target,'prepare','final_check')
                yield dict(ctx, design={'status':'needs_context'}), (
                    'resolve_units','defer_analysis','hold','audit_inputs')
                if not summary:
                    yield dict(ctx, request=question+'，做组间及访视时间的统计检验'), (
                        'check_statistics','plan_inference','hold','audit_statistics')
    for target, queries in (
        ('repair_layout', ('组图面板留白太宽，图例合并', '调整小图间隔，保留顺序和数据', 'align panel letters and margins')),
        ('repair_color', ('几个子图的物种颜色不一致', '整版统一颜色，形状和顺序保持', 'match colors across panels')),
        ('audit_statistics', ('子图 B 的比较方向反了', '复核跨面板的显著性校正', 'recheck adjusted p values in panel C'))):
        stats = target=='audit_statistics'
        for text in queries:
            for fields in ([],['species','family','count'],['group','time','unit','value']):
                yield dict(request=text, family='multipanel', stage='revision', data={'columns':fields}), (
                    'inspect_change','defer_analysis' if stats else 'preserve','hold' if stats else 'rebuild',target)


# Human-written *validation* questions, never mixed into fitting. The gallery
# test partition need not contain a single multi card. Test briefs live outside.
PANEL_VALIDATION = (
    ('multi', '银鲳的物种树、共线性和家族扩张收缩要排成大图'),
    ('multi', '帮我把图一那棵树和图二的同源基因数做在一块儿'),
    ('multi', '上半部看演化关系，底下一整行展示基因组位置跟邻域连线'),
    ('multi', 'A 放染色体锚点，B 放进化树，右下角是拷贝数的热图'),
    ('multi', '共有基因交集、泛基因组大小、各自独有的数量，拼起来给我'),
    ('multi', '这两张一个是受体树一个是柱状图，按树的行序合在一页'),
    ('multi', '比较基因组投文章那种复杂组图'),
    ('multi', '把细胞比例跟降维结果并列，各画各的，公用一个图例'),
    ('multi', '有个火山图还有聚类热图，能不能排到同一张上'),
    ('multi', '主图和附图合并，保留 A 到 F 的顺序'),
    ('multi', 'Can you build a figure from the species phylogeny, synteny map and enrichment bars?'),
    ('multi', 'Group the heatmap with those two boxplots into a single plate'),
    ('multi', 'I need an overview with a tree flanked by copy number bars and a matrix'),
    ('multi', 'Give the UMAP and proportions separate panels under one legend'),
    ('multi', 'Arrange the phylogeny across the top, put chromosome links underneath'),
    ('multi', 'A map over a PCA over a composition chart, all on one sheet'),
    ('multi', 'A. volcano B. Venn C. clustered heatmap; keep this order'),
    ('multi', 'Fit the patient flow and Kaplan Meier plot onto one page'),
    ('genome', '银鲳比较基因组先给我画个共线性图就行'),
    ('tree', '画一棵进化树，在树上标出家族扩张收缩'),
    ('genome', '不同物种的染色体用共线带连起来，做成一幅图'),
    ('heatmap', '给拷贝数矩阵加个聚类树，行列都要注释'),
    ('circular', '把染色体和多个注释轨道都画在同一圈图上'),
    ('composition', '细胞类型做堆叠占比，各处理放一块比'),
    ('distribution', '箱线图跟原始散点叠在一起用同一个轴'),
    ('scatter', '所有个体放在同一个 PCA 坐标系中'),
    ('difference', '上调下调都在同一张火山图，用两个颜色'),
    ('bars', '扩张和收缩各一根柱子，并排放'),
    ('tree', 'One dated species tree for the silver pomfret genome comparison'),
    ('genome', 'I only want the synteny diagram from that multi panel figure'),
    ('heatmap', 'A heatmap with row colors and a dendrogram, no adjacent panels'),
    ('sets', 'Combine the four gene lists in one UpSet diagram'),
    ('network', 'Put the receptors and ligands in one interaction network'),
    ('time', 'All visits side by side along time, use lines for repeated measurements'),
    ('correlation', 'Show a matrix of correlations for the two data sets'),
    ('clinical', 'One survival plot with groups sharing a risk table and legend'),
)
