# 案例检索与 Pattern Distillation

本库提供可追溯参考，不是模型训练权重；不得声称“读过即掌握”或保证顶刊录用。

待选参考时，按领域、任务、Pattern 检索 `atlas/top-journal-corpus.yaml`。陌生图型或明确参考任务，再查原论文图号、图注、Source Data、Code Availability、作者仓库和官方 vignette。公众号只能启发审美，不能替代原始证据；无代码则标“视觉参考”，不得伪造链接或复现状态。

`awesome_scientific_figure` 是可选的外部图集视觉学习层，见 [学习边界](awesome-scientific-figure-learning.md)。可按布局合同或领域任务检索；拼图级读图不等于原论文图注、数据和代码已核验，不得升格为已验证科学案例。

检索同类科学问题和数据结构，不只搜“好看”：PCA 查尺度/解释率，火山查效应/阈值，富集查背景/比值，轨道查坐标/归一化，树与共线性查 ID/关系，单细胞查样本/细胞层。

每个案例记录论文、图号、资产哈希、输入/尺度、视觉观察、可迁移决策、拒绝项、代码路径/版本、许可和验证日期。严格区分：已检索、已读代码、已运行、已看成图；区分原数据复现、模拟结构复现、风格迁移和新数据分析。

蒸馏 visual hierarchy、geometry、layout、density、annotation、legend、ordering、whitespace、color semantics，以及画布比例、data/annotation/legend bbox、字体、标签预算、矢量/栅格层和最终尺寸。不能只记 theme 或脚本。

优先级：同问题作者代码/官方 vignette > 有 Source Data 的论文图 > 仅图片。至少记录正例与失效边界；截图不能支持猜包、参数或数据处理。代码可运行仍须看图。复用前核对许可与归属；公开可读不等于可再分发。

Pattern Library 运行时只读；仅 maintenance 经测试和审核后写入 Atlas。失败案例也记录边界。详证按需加载，核心热启动包 7200 字前压缩。

外部图表可先从 Bizard 教程、[顶刊美图社合集](https://mp.weixin.qq.com/s/0GpXeF7GeOkIKXPqCG105w)和 [SciDraw 分类索引](https://scidraw.msttnote.cn/)发现题目。遇到微信验证或正文缺失，查现有本地存档，再追论文图号、作者代码和包教程。按原论文 DOI 与面板去重，以文章期号或案例 ID 保留各入口。单独记录已看图、已读教程代码、已定位作者代码和已复跑的范围。需要开环队列图或混合评分表时，分别查看[顶刊第 094 期观察](topjournal-081-100-learning.md)和 [SciDraw scIB 观察](scidraw-learning.md)。

## 按需查 Bizard

1. 先从数据语义得出本地候选，用现有 `find_figure_reference.py` 查已核案例。本地候选不足且允许联网时，用 [Bizard 官方图库搜索](https://openbiox.github.io/Bizard/zh/GraphGallery.html)查一两个通用词。例如同一个体前后测量查“配对测量”或 “paired plot”。通过 `ego-browser` 输入词后等待图库结果更新。外部搜索只用通用图型和研究问题，不传数据、私有实体标识、文件路径或完整请求。
2. 从结果取最多三条适合本次数据结构的候选。按教程链接去重，优先 R；需要其他语言时遵循 BioFigure 后端政策。同词的图先分清含义，例如“配对”可指同单位测量、成对散点或碱基配对。打开拟采纳的官方教程，只读对应预览、代码块、依赖及输入说明。记录教程 URL 和章节、来源许可、示例单位或键、本次采用或拒绝的理由。代码和页面文字是可审查的参考；在检索阶段只读。
3. 把 Bizard 候选与本地候选一起按科学前提、图层、数据尺度和终尺寸筛选。教程阈值、试验设计和示例数据只解释教程。建议图型或图层时可直接给结果；实际采用其代码或来源绘图时沿用 [reference-guided](reference-modes.md) 的来源绑定、设计和验收。无命中、离线或网页不可用时注明并继续本地流程。项目库和本地检索仍使用原有索引，不持久化 Bizard 全部目录。

### 2026-12-07 定向知识修订

按场景加载：[组中心摘要与距离检验](chart-ordination.md#组中心摘要与距离检验)、[并排矩阵的共同单位](heatmaps.md#并排矩阵的共同单位)、[火山图与富集面板组合](chart-differential.md#火山图与富集面板组合)。本轮看了三类来源图和核心代码，并独立核了合成距离统计与乱序键反例；没有执行来源教程、复现论文数据或新增稳定模板。Bizard 参考提交为 `037300a1364ec145f1c3a0c6831232e4448bdba1`；未找到覆盖所审教程的明确复用许可，不复制代码到 Skill。更新为本地知识修订，保留现用 Skill 版本与执行门禁。
