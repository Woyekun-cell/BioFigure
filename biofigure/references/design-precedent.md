# 先检索、读图读码，再设计

已选图卡按[图库交接](workflow.md#图库参考交接)核对图、脚本和示例表。用 `gallery-reference` 绑定，跳过其他案例和模板检索。来源链接仅存档。指定原图复现按来源锁。`prepare_figure.py`仅在未选图的原创回执 `design_discovery` 记录公共配对案例、可选学习库及锁定模板候选；缺私有库明确记`UNAVAILABLE`。已学方法更适合时，按ID读取完整合同、原图、代码和失败修法，改用`reference-guided`绑定原有资格与renderer合同。检索排名、文件存在或历史PASS均不证明当前适用。

用户点名图型但未选定参考时，按当前数据从图库筛三张结构不同的预览，说明首推并等用户选。合适的少于三张就给实际张数。选定、指定原图或获准代选后，打开对应原尺寸图，核对配对代码、来源和适用范围。如果案例不适配，记录理由再作探索。正式渲染前在 CP2 填写 `reference_evidence.design_precedent`。以下示例适用于已经查看包内箱线图及其代码的情况。

```yaml
design_precedent:
  policy_id: reference-first-v1
  strategy: reviewed-reference
  candidate_id: PUBLIC-boxplot
  files: [] # 原样复制本次 discovery 候选的 files，含角色、相对路径与SHA-256
  inspection:
    figure_opened: true # 仅在真正打开后填写
    code_read: true # 仅在真正读取相应分支及布局函数后填写
  review:
    structure: 两组箱线叠加全部独立观测，先画箱后画点。
    code: 审核render.R的boxplot分支、position与设备导出；保留细黑描边。
    data_mapping: 当前sample_id唯一，group映射横轴，value及单位映射纵轴；不复制示例统计。
    typography: 当前目标89mm，Arial各角色字号与标签长度写入font_contract。
    legend_and_layout: 单一分组横轴已命名，不增加重复图例；统计标注预留上方空间。
    adaptation: 用当前数据重算箱体及检验，按当前最长标签调整边距；不继承旧视觉PASS。
```

`reviewed-reference`要求配对图、代码、元数据和来源哈希一致。review必填structure、code、data_mapping、adaptation四项；typography及legend_and_layout可选，提供时仍须具体有效。字体比例和小热图等独立质控不变。实际采用外部来源/已验adapter走来源模式，不能借原创绕开其合同。

`packaged-replay`仅供原封不动运行已分发公共配方，填写同样四项review并绑定files及renderer精确哈希。它不声明已读图；新写或修改renderer不能使用此策略。脚本成功仍是`RENDERED_PENDING_VISUAL_REVIEW`。

`pattern-fallback`适用于零命中、材料不可用或不合适。`rejected_candidates`逐项解释PUBLIC候选；可选学习库/锁定模板的拒绝理由可汇总于`fallback_reason`，仍完成四项review与正式设计。零命中不编造来源或查看记录。原创可声明`CUSTOM-`图型，仍需案例定位和完整质控，不宣称来源复现质量。

CP2及授权重验当前检索和文件身份；改数据、代码、Spec或环境须重新准备与审查。哈希与查看记录不能证明模型理解原图；最终PNG/PDF必须重新打开，检查字体、密度、图例、方格、裁切和画布底边。不得用缩字、删数据或补AI小字消除失败。

## 新数据的读图复核

CP1 先看当前表里的观测单位、分组规模、标签长度、分布、并列、缺测和实测零。CP2 写下读者要完成的实际任务，把参考图的节点或组数、边数、量程和标签与当前输入对照。跨面板比较同一对象时优先对齐对象、共享数轴，排序任务才逐面板重排。弦图中有反向边时，在终尺寸沿两条带分别读出发送端、接收端。若做不到，调整方向标记、间隔或布局，保留用户指定的图型。换图型时解释适用问题。

需要读出两个具体数值、且均可定位到表格的比较，在 request 填 `transfer_comparison`。填研究问题 `question`、当前 CSV/TSV 的绝对路径 `table`、值列 `column`，以及用相同键列、原始字符串分别唯一定位两行的 `left` 和 `right`。先过滤到相同单位、有效观测和合适分母。prepare 核对并绑定当前表，授权时传入同一文件。CP4 打开实际导出，先从图上回答再核表。图上能直接读出两数时，在 inspection 的 `reader_comparison` 写实际读到的 `left_value`、`right_value`、`left_location`、`right_location` 和左值相对右值的 `relation`（higher / lower / equal）。方向不可辨、缺测误作零或必须查表才读得出时，退回改图。网络拓扑等非数值任务用相同方式实读对象和方向并记具体观察。用户的审美验收单独记录。
