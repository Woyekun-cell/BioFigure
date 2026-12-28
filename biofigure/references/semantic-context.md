# 数据语义与研究情景

适用于原始观测、矩阵、汇总表、分析结果和未指定图型的请求。列名、数值类型及文件后缀只是线索；不能据此认定生物学含义。

## 先获取事实

读实际文件、数据字典、样本表与用户上下文。CSV/TSV可运行：

```bash
biofigure profile data.csv --group condition --unit subject
```

参数仅使用已确认的列，可重复 `--group`。不确定实验单位时省略 `--unit`，不要猜。JSON默认到标准输出；需留存时写项目 `work/本次任务/`。XLSX、R对象、AnnData使用其读取工具，记录同等事实，不能只改后缀。

对分组响应加 `--value value --sampling independent|repeated|summary`；数值型时间轴另加 `--time visit`。按每组实际有响应的单位数选点图或经验累积分布；每组至少 40 个单位是默认显示策略，不是统计学阈值。配对键冲突时先解决，汇总表只展示有依据的估计值和误差。返回的图库查询用来找候选代码；复用时必须重算坐标、间距和本次统计值。

多个图层通过 ID 拼接时，先验证主表到注释表是否每行恰好匹配一行。例如 `biofigure profile points.csv --join-to samples.tsv --join-key sample_id sample_id`。复合键重复传 `--join-key 左列 右列`。向用户报告会影响图层的缺列、空键、失配或重复。键检验通过后再核对字段的科学含义、单位和变换。

核对行列、ID、缺失、重复、范围、分组行数、独立单位数、测量层级、配对完整性、时间/剂量间隔、单位/变换、误差定义、批次及混杂。大对象可分块；若抽样，明确范围，不把抽样统计写成全量。

## 再解释情景

`semantic_context`包含：`question`、`data_level`、`entities`、`column_roles`、`experimental_unit`、`design`、`comparison_direction`、`units_transforms`、`evidence`、`assumptions`、`unknowns`。

每项判断记录依据（文件/字段/用户陈述），标为已知、推断或未知；不输出虚构概率。优先级：明确实验说明、数据字典和实际数据；冲突时先解决冲突。数值ID不是连续测量；行数不等于生物学n。探索任务先用中性问题，不预设“上调/显著/有效”。

目标不明时，给探索性建议和假设；实验单位、配对、分母、效应方向等会改变结论的缺口，集中问最小必要问题。可继续无依赖的QC，不反复问已知事实。

先用一句可核对的话重述生物学问题：“在什么组织、时间或条件下，以哪个单位比较什么响应，想看异质性、效应大小、协同变化还是机制线索？”区分处理施加的单位和实际测量的单位。例如饲料按缸分配时，鱼是测量对象，缸是该处理的实验单位。同尾鱼的两个组织可按鱼 ID 对应，独立取样的时间点不能连成同一尾鱼的轨迹。若同一组学表既能做 QC 也能强调差异，分别说明结论和需要的证据。

## 决策与衔接

先按科学有效性筛选，再按问题、分布、密度和最终尺寸排序，见 [情景映射](semantic-scenarios.md)。首选1种，必要时备选1–2种，不为凑数推荐。

`chart_decision`记录 `status`（ready/conditional/needs_context）、`recommended`、`alternatives`、`rejected`、`rationale`、`required_fields`、`missing_fields`、`mappings`、`claim_limits`。备选和排除项各说明原因。ready仅代表选图信息足够，不代表统计/渲染已通过。

确认后将科学角色、领域、图型和字段传入既有route、Pattern检索与方法合同；科学前提不得被审美或案例匹配分数覆盖。数据、目的、配对或变换改变时重做受影响决策。

读参考案例时先拆解它的数据形状、统计含义、图层和布局。逐项说明哪些做法能迁移，哪些依赖原教程的配对、分母、变换或筛选。优先从 BioFigure 已核验案例中选择匹配的实现，再按当前数据确定阈值、组序、配色和版式。

来源与边界见 [参考依据](semantic-sources.md)。

请求统计推断时，同时按 [统计流程](statistics-workflow.md)确认主效应、交互、简单效应、对照/全部比较等意向；选对图型不代表已选对检验。
