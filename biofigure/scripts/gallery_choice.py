"""Route profiled tables to compatible gallery designs. Never infer missing statistics."""
import re
from collections import Counter
from gallery_ranking import intent, normalize, labels, describe

# Match whole column names, never file names, IDs in the gallery or cell contents.
def key(name):
    return re.sub(r'[\W_]+', '', normalize(name))


def style_request(request):
    return bool(re.search('收藏|星标|喜欢的|惯用|偏好|我的审美|favorite|favourite', request))


def advise(request, profile, *, time_column=None, groups=()):
    cols = profile['columns']
    names = {}
    for name in cols:
        k = key(name)
        names[k] = None if k in names else name  # ambiguous alias
    parsed = intent(request)
    text = parsed['text']
    marks, details = parsed['marks'], parsed['details']

    def find(aliases, numeric=False, levels=1):
        for alias in aliases.split():
            name = names.get(alias)
            if name and cols[name]['unique_nonmissing_values'] >= levels:
                if not numeric or cols[name]['observed_type'] == 'numeric':
                    return name

    def num(aliases):
        return find(aliases, True)

    def asks(pattern):
        return re.search(pattern, text)

    def stop(reason):
        return dict(status='needs_context', reason=reason)

    def choose(goal, query, *fields, avoid='', anchor='', check='核对实验单位、字段含义及缺失值'):
        # Preserve explicit geometry and exclusions. Do not feed column names back
        # into the text ranker: "gene_set" is not a request for an intersection.
        inferred = intent(query)
        if parsed['excluded'] & (inferred['marks'] | inferred['details']):
            return stop('现有字段对应的设计与本次排除条件冲突，请核对目标图层')
        compatible = {'scatter'} if 'umap' in inferred['marks'] else set()
        if marks - inferred['marks'] - {'curve', 'dotplot'} - compatible:
            return None  # Keep the existing route for a different requested chart.
        return dict(status='conditional', goal=goal, query=query,
                    fields=list(dict.fromkeys(f for f in fields if f)), check=check,
                    exclude=sorted(parsed['excluded']), avoid=avoid.strip('|'),
                    anchor=anchor,
                    required=sorted(details & ({'circular','faceted','two-column','number','leader','marginal','half'}
                                             | ({'blend'} if 'umap' in inferred['marks'] else set()))),
                    favorite=style_request(text),
                    simple=parsed['simple'], rich=parsed['rich'])

    decision = profile.get('chart_decision', {})
    if decision.get('status') == 'needs_context':
        return stop('采样设计或测量列需要核实，暂不推荐依赖分组或连线的图')
    if not profile['rows']:
        return stop('输入表没有数据行')
    group = find('group groupid cluster condition contrast domain tissue celltype arm 分组 组别 组织 细胞群',levels=2)
    gene = find('gene geneid genename marker feature symbol 基因 基因名')
    effect = num('logfc log2fc avglog2fc avglogfc log2foldchange')
    p = num('padj pvaladj adjpval padjust padjusted fdr qvalue pvalue pval p 校正p值 显著性')
    sets = find('set geneset pathway 基因集 集合')
    group = next((k for k in groups if k in cols and cols[k]['unique_nonmissing_values'] >= 2), group)
    time = time_column or find('time timepoint visit day week 时间 时间点',levels=2)
    unit = profile.get('declared_unit_column') or find('subject subjectid patient patientid individual animalid donorid 受试者 个体 患者')
    value = decision.get('measurement') or num('value expression score abundance measurement 表达量 数值')
    linked = decision.get('sampling') == 'repeated' or 'paired' in details or asks(
        r'同一(?:个体|受试者|患者|只|人)|逐只|每(?:位|个)(?:个体|受试者|患者)|随访|within.subject')
    direction = find('direction regulation 方向 调控方向',levels=2)
    tally = num('count n ngenes numbergenes 数量 计数')
    study = find('study cohort dataset 研究 队列',levels=2)
    if not marks - {'bubble'} and direction and tally and (study or group) and asks('计数|多少|数量|上调|下调|count'):
        return choose('比较各组不同变化方向的计数','差异方向气泡图',study or group,direction,tally,
                      anchor='方向|direction',check='核对计数口径与分母，不能反推出逐基因效应或显著性')
    if not marks and asks('显著差异基因|差异基因|上调和下调|差异表达') and not (effect and p):
        return stop('火山图或差异基因筛选缺少数值型效应量或显著性列，需先核实差异结果')
    if 'volcano' in marks and not (effect and p):
        return stop('火山图缺少数值型效应量（对数倍数变化）或显著性列，不能用标准误或原始表达量代替')
    if 'umap' in marks and not (num('umap1') and num('umap2')):
        return stop('需两列数值型 UMAP 坐标及对应细胞标识')
    roc = [num('fpr falsepositiverate 假阳性率'), num('tpr sensitivity 真阳性率 灵敏度')]
    truth = find('truth outcome label case 结局')
    predicted = num('predicted predictor score probability risk 预测概率')
    observed = num('observed observedrate 实际发生率')
    binary = truth and cols[truth]['unique_nonmissing_values'] == 2 and predicted
    if 'calibration' in marks and not (predicted and (observed or binary)):
        return stop('校准需要预测概率和实际结局或分箱后的观察比例')
    if 'roc' in marks and not (all(roc) or binary):
        return stop('ROC 需要成对的假阳性率和真阳性率，或逐例二分类结局与预测值')
    threshold, benefit = num('threshold pt 阈值'), num('netbenefit nb 净获益')
    if asks(r'决策曲线|净获益|net benefit|\bdca\b') and not (threshold and benefit or binary):
        return stop('决策曲线需阈值及净获益，或可核验的结局和风险概率')
    if 'map' in marks and not (num('lat latitude 纬度') and num('lon lng longitude 经度') or
                               find('country location region province geometry 地区 国家')):
        return stop('地图缺少坐标或可与地理边界连接的区域键')
    if 'forest' in marks and asks(r'风险比|hazard|\bhr\b') and not num('hr hazardratio 风险比'):
        return stop('风险比森林图需要明确的 HR 估计及区间，不能直接用随访时长代替')
    if effect and p and (gene or 'volcano' in marks) and not asks('相关|富集排名|correlation|集合交集|仅看表达|阳性比例|检出占比|阳性细胞'):
        if asks('校正|调整后|adjusted|fdr') and key(p) in ('p','pval','pvalue'):
            return stop('只有原始 P 值，需要指定校正后的显著性列')
        summary = cols[p]['finite_numeric_summary']
        if summary['min'] < 0 or summary['max'] > 1:
            return stop('显著性列超出 0 到 1，请核实单位和是否已取对数')
        if ('faceted' in details or 'grouped' in details or asks('多组|各组|拆成小面板|分开小图|分开展示')) and not group:
            return stop('分组差异展示还需要可区分的组别或比较列')
        if asks('基因集|gene.set') and not sets:
            return stop('需要基因与基因集的对应关系，不能仅凭差异结果添加集合轨道')
        layout = ('基因集轨道' if sets and asks('基因集|gene.set') else
                  '分面' if 'faceted' in details or asks('拆成小面板|分开小图|分开展示') else '多组' if group else '简单')
        return choose('比较变化方向、幅度与显著性', layout+'火山图', gene,effect,p,group,sets,
                      avoid=('' if group else '多组|分面|多分组') + ('|基因集' if not sets else ''),
                      check='核对比较方向、对数底、P 值校正和零值处理')
    if threshold and benefit and (asks('阈值|净获益|决策|获益|收益|threshold|benefit') or not binary):
        return choose('比较不同决策阈值的净获益','决策曲线',threshold,benefit,anchor='决策|decision')
    if predicted and (observed or binary) and ('calibration' in marks or asks('实际|校准|一致|calibrat')):
        probabilities = [predicted, observed] if observed else [predicted]
        if any(cols[k]['finite_numeric_summary']['min'] < 0 or
               cols[k]['finite_numeric_summary']['max'] > 1 for k in probabilities):
            return stop('校准需 0 到 1 的概率与观察比例，核对单位或转换方式')
        return choose('核对预测概率与观察比例','预测概率校准曲线',predicted,observed or truth,
                      check='核对概率范围、分箱与分母，不能将判别能力当作校准')
    if all(roc) or binary and asks('区分|判别|分类|灵敏度|特异|roc|discriminat'):
        if all(roc) and any(cols[k]['finite_numeric_summary']['min'] < 0 or
                            cols[k]['finite_numeric_summary']['max'] > 1 for k in roc):
            return stop('核对两列比率的单位，需要 0 到 1 的假阳性率和真阳性率')
        return choose('比较分类灵敏度与假阳性率',('双组' if group else '单模型')+'ROC曲线',
                      *(roc if all(roc) else [truth,predicted]), group,avoid='' if group else '双组',
                      check='核对阳性定义、分组和验证集')
    hr,lo,hi = num('hr hazardratio 风险比'),num('lo low lower cilow cilower lower95'),num('hi high upper cihigh ciupper upper95')
    if hr and lo and hi:
        if any(cols[k]['finite_numeric_summary']['min'] <= 0 for k in (hr,lo,hi)):
            return stop('风险比及上下限需为正数，核对是否为对数尺度')
        return choose('比较风险比及区间',('双分组' if group else '')+'HR森林图',hr,lo,hi,group,
                      check='核对参照组、区间置信水平和上下界顺序')
    if hr and ('forest' in marks or asks('上下限|区间|不确定性')):
        return stop('缺少风险比的区间上下限，请确认区间来源')
    duration = num('duration treatmentduration 疗程')
    if unit and duration and find('treatment therapy 治疗') and asks('治疗|应答|疗程|response|duration'):
        return choose('逐人对齐治疗时长和应答事件','患者泳道图',unit,duration,find('treatment therapy 治疗'),num('responsetime'))
    x,y = num('umap1'),num('umap2')
    if x and y and ('umap' in marks or asks('降维|簇内|嵌入|细胞群|细胞簇|点云|embedding')):
        color = find('celltype type cell cluster seuratclusters label group 细胞群')
        if 'blend' in details and len([k for k,c in cols.items() if c['observed_type']=='numeric'
                                       and k not in (x,y,color) and not re.search(
                                           'id$|^row|^source|^seurat|^cluster|^group|^time|order$|^rep$', key(k))]) < 2:
            return stop('双基因混色需两列按细胞对齐的表达量，仅有坐标和标签不够')
        layout = '簇内标注与短引线' if asks('簇内|群内|内部写') else text
        layout = re.sub(r'点云|散点图?|scatter(?:plot)?',' ',layout)
        return choose('显示嵌入坐标中的细胞分布','UMAP '+layout,x,y,color,
                      avoid='' if 'circular' in details else '环形|分时|密度|混色' if 'blend' not in details and 'gradient' not in details and not asks('时间|密度') else '',
                      check='核对逐细胞 ID、坐标来源及实际着色列')
    frac,avg = num('fraction pctexpressed pctexp percentexpressed 阳性比例 占比'),num('average avgexp meanexpression 平均表达量')
    if gene and group and frac and avg:
        return choose('同时比较表达强度和阳性比例','标记基因气泡图',gene,group,avg,frac,
                      check='大小映射比例，颜色映射平均表达，核对比例单位与分母')
    term = find('term pathway geneset description 通路 条目')
    nes = num('nes normalizedenrichmentscore')
    if term and p and (nes or asks('通路|富集|功能|条目|enrich|\bgo\b')):
        size = num('size termsize count numbergenes overlap 数量')
        if nes and size:
            return choose('比较富集方向、基因集大小和显著性','NES 排序气泡图',term,nes,p,size,anchor=r'nes|标准化富集')
        if study and size:
            return choose('比较多研究的通路富集证据','跨研究通路富集气泡矩阵',study,term,p,size,anchor='富集|enrichment',avoid='桑基|堆叠|nes')
        return choose('比较通路显著性排序','富集条形图',term,p,size,anchor='富集|enrichment',avoid='气泡|网络|桑基')
    chrom,pos = find('chr chromosome 染色体'),num('bp pos position 位置')
    if chrom and pos and p and (find('snp rsid variant') or asks('位点|gwas|关联')):
        return choose('定位沿染色体分布的关联信号','GWAS曼哈顿图',chrom,pos,p,avoid='镜像|差异',check='核对参考版本、位点坐标和显著性阈值')
    if all(find(a) for a in ('achr chr1 seqid','bchr chr2 seqid2')) and all(
            num(a) for a in ('astart start1 start','aend end1 end','bstart start2','bend end2')):
        return choose('比较两侧基因组区段的顺序与方向','基因组共线性图',*(find(a) for a in ('achr chr1 seqid','bchr chr2 seqid2')),
                      avoid='核型|环形|多轨|注释|放大')
    if find('k',levels=2) and find('component ancestry') and num('q proportion'):
        return choose('比较各 K 下个体祖源比例','多 K 值祖源比例堆叠柱状图',find('k'),find('component ancestry'),num('q proportion'),avoid='残差',
                      check='核对个体顺序、成分对齐和比例分母')
    if gene and sets and asks('集合|名单|交集|共享|共有|特有|overlap|intersect'):
        return choose('比较集合交集与特有成员','基因集合UpSet图',gene,sets,avoid='地图|热图|环形')
    sample,event = find('sample sampleid patientid 样本'),find('event mutation variantclass 突变')
    if sample and gene and event:
        return choose('逐样本比较基因事件共现','突变景观图',sample,gene,event,avoid='表达|临床|注释',
                      check='核对样本全集及未检测与无事件的区别')
    src,dst,weight = find('source sender ligand 来源'),find('target receiver receptor 目标'),num('prob weight strength score 权重')
    if src and dst and weight and asks('细胞|通讯|信号|配体|受体|cell'):
        matrix = asks('逐对|行列|矩阵|大小|气泡|matrix|bubble') or 'network' in parsed['excluded']
        return choose('比较发送与接收细胞的信号强度','细胞信号交互强度气泡图' if matrix else '环形通讯网络',src,dst,weight,anchor='信号|通讯|signaling|communication',
                      check='核对方向、信号通路与权重口径，不从参考图沿用分子名称')
    left,right = find('guilda nodea'),find('guildb nodeb')
    if left and right and weight:
        return choose('比较两类节点间的加权连接',('双条件' if group else '')+'加权二部网络',left,right,weight,group)
    stages = [k for k in cols if re.fullmatch(r'(?:day|week|visit|t)\d+|baseline',key(k))]
    count = num('trackedcells flow count')
    if len(stages)>=2 and count and asks('追踪|状态|转移|流向|transition'):
        return choose('展示跨阶段的状态流向','细胞状态桑基图',*stages,count,anchor='细胞|cell',check='需真实转移计数，边际组成不能推出个体转移')
    mean,error = num('mean estimate 均值'),num('se sem stderr 标准误')
    if time and mean and error and not value:
        if linked:
            return stop('汇总均值和标准误不能恢复逐个体记录，需个体 ID 和各访视的原始值')
        return choose('比较均值随时间的变化及不确定性','分组时序与误差带',time,group,mean,error,
                      check='标明标准误的定义，不能当成个体波动或置信区间')
    if linked and asks('随访|时间|轨迹|时序|配对|前后') and not (unit and value):
        return stop('个体连线需要明确的个体标识、测量值与对应访视或条件')
    if unit and value and time and linked:
        if time not in cols or cols[time]['unique_nonmissing_values'] < 2 or cols[unit]['missing_rows']:
            return stop('需要完整的个体标识和至少两个访视时间，不能擅自连接观测')
        if decision.get('sampling') in ('independent','summary') or cols[unit]['unique_nonmissing_values']==profile['rows']:
            return stop('没有可核实的重复观测，不推荐个体连线')
        protein = find('protein proteinid 蛋白',levels=2)
        return choose('按个体查看重复测量变化','时序热图与重复测量轨迹' if protein else '重复测量时序图',
                      unit,time,value,protein,anchor='重复测量|repeated',avoid='' if protein else '热图',check='核对个体与访视联合键及缺访，不能跨个体连线')
    if decision.get('recommended') in ('unit-points','empirical-cdf','summary-points','group-trends'):
        return None  # retain the sampling-aware recommendation
    if group and value and asks('分布|观测|离散|distribution') and not linked:
        return choose('比较组间分布并保留观测点','分组云雨图',group,value,avoid='重复测量|配对|差异',
                      check='核对独立单位和每组样本量，小样本优先用原始点')
    return None


def prioritize(cards, rows, stars, choice):
    """Reorder only after geometry and data checks. Never mutate cached records."""
    query = intent(choice['query'])
    forbidden = set(choice['exclude'])
    family = query['marks'] - {'dotplot','scatter','curve'}
    traits = {'circular','rectangular','gradient','paired','faceted','horizontal','annotated',
              'multi-track','triangle','outline','leader','stacked','marginal','two-column'}
    # Repeated structural evidence transfers only within a matching figure family.
    votes = Counter()
    for ident in stars & rows.keys():
        item = describe(rows[ident])
        if family and family <= item['marks']:
            votes.update(item['details'] & traits)
    preferred = {k for k,n in votes.items() if n >= 2}
    result = []
    required = set(choice['required'])
    for card in cards:
        ident = card['method_id']
        item = describe(rows[ident])
        tags = item['marks'] | item['details']
        if (forbidden & tags or card.get('missing') or card.get('layout_only')
                or (choice['avoid'] and re.search(choice['avoid'],item['name']))):
            continue
        if choice['anchor'] and not re.search(choice['anchor'],item['name']):
            continue
        if not required <= tags:
            continue
        score = card['score']
        reason = card.get('selection_note','')
        if not choice['simple']:
            if ident in stars:
                score += .55
                reason += '，符合本机星标'
            elif preferred & tags:
                score += .35
                reason += '，同类星标常用'+labels(preferred & tags)
            if choice['rich']:
                score += .15 * min(3,len(tags - family))
        note = (choice['goal']+'，字段 '+'、'.join(choice['fields'])+'。' if choice.get('fields') else '') + reason
        result.append(dict(card,score=score,selection_note=note))
    return sorted(result,key=lambda c:(not (choice['favorite'] and not choice['simple'] and c['method_id'] in stars), -c['score']))


def personal_order(cards, rows, stars, request, parsed):
    # A direct title or a request for simplicity outranks inferred aesthetics.
    if not cards or parsed['simple'] or not parsed['marks'] or not style_request(parsed['text']):
        return cards
    if normalize(cards[0]['title']) == normalize(request):
        return cards
    selected = prioritize(cards,rows,stars,dict(query=request,exclude=parsed['excluded'],
                          required=parsed['details'] & {'rectangular','circular','faceted','number','leader'},
                          simple=False,rich=parsed['rich'],favorite=True,anchor='',avoid=''))
    return selected or cards
