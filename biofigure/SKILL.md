---
name: biofigure
description: Select, draw, reproduce or audit biological figures, PyMOL protein structures (PDB/mmCIF, Baker style), ImageGen mechanism diagrams and editable SVG/PPTX graphical abstracts. Not for prose editing or slide layout. 按数据选图，判断适合的图型，绘制、复现、审查、修改生物科研图，按期刊组图。蛋白质结构美化。生成机制图、图形摘要与可编辑稿。管理图库、星标与偏好。
metadata:
  author: BioFigure contributors
  tags: "bioinformatics, scientific-visualization, figure-reproduction"
---

# BioFigure 3.10.0

## 按请求开始

[BioFigure Agent](agents/biofigure.md) 读数据、选色、记偏好。组合图优先同轴叠加。批量用 [batch](references/batch.md)。

先定位 Skill 根目录，用 `bin/biofigure`。新会话运行 `biofigure update --notice`，有更新简报。按[提问与进度](references/workflow.md#提问与进度)用 `request_user_input_async`。

| 请求 | 入口 |
|---|---|
| 蛋白设计、结构比较、密度、多视角、复合体组装 | 进入[蛋白设计专家](agents/protein-design.md)，用 `biofigure protein --request "绘图目的"` 匹配结构证据、相机、配色和组图方法。 |
| 蛋白结构、对接图、互作放大 | [biofigure structure](references/protein-structure.md) 默认 Baker，锁视角。 |
| 机制图、图形摘要、插图 | [ImageGen](skills/biofigure-mechanism/SKILL.md) 生图。[图片转 SVG/PPTX](skills/biofigure-mechanism/references/editable.md) 已整合 Scientific Illustrator 和 cell_su7。按[编组](references/schematic-mechanism.md#可编辑对象重建)做 `biofigure check-objects` 和试移。 |
| 咨询或指定图型 | 读[数据语义](references/semantic-context.md)后预览。只问建议则止于选图。 |
| 已选图卡或同款换数据 | 按 ID 走第 2 步。 |
| 首次复现指定原图或论文面板 | 用目标图、作者代码和输入[锁定范围](references/reference-modes.md)。 |
| 主图拼版 | [期刊排版](skills/biofigure-layout/SKILL.md) |
| 修改或审图 | 核当前图、Spec 和[变更范围](references/workflow.md#按变更范围复核与收口)。 |
| 图库维护 | [归档](references/personal-gallery.md#图卡归档)图、代码、输入。[缓存与更新](references/personal-gallery.md#缓存与更新)。 |
| 个人收藏、星标 | [本地 gallery](references/personal-gallery.md#日常命令) |
| 两组时间响应试画 | `biofigure preview-time` |

## 先理解研究，再选图

用 `biofigure agent plan --input 表.csv --request "科研问题、实验设计、审美要求"` 核字段、单位、尺度与分组。指定原图、复现或续改直接核对来源与输入。

1. `biofigure find --cards --input 表.tsv --query "问题与图层"` 可重复传 `--query`。完整部署优先读本机。只装 Skill 时先查索引，选定后按图卡取件，离线用 `--offline`。按[参考规则](references/workflow.md#参考硬门)核图，最多三张，标首推与模拟例。
2. 用 `biofigure find --cards --case-id ID --handoff --reuse-dir work/reference` 核图、脚本和表，按[图库参考交接](references/workflow.md#图库参考交接)复跑副本，JSON 合入 prepare。
3. 另找方法用 `biofigure find --query "图型与问题"`。按[数据画像](references/selection.md)核映射。

## 从已选方案到交付

主图与侧图用[图形表达数值](references/layout.md#坐标与数值表达)，不逐项抄数或排成三线表。直角坐标默认保留双轴、短刻度、标签、变量及单位。精确值留数据文件。

逐层核主侧图、嵌图、轨道、注释及图例。填充按配色选[黑、灰或浅白细描边](references/mark-opacity.md#按图型描边)，图例同步。热图用细淡方格。堆叠柱只描外缘，段间无缝，图例键逐个描边。指定样式、原样复跑及语义边色优先。

**图例从属主图。** [独立定字号并实测](references/layout-spacing.md)，含色标、共享及手写图例。标签约刻度九成，标题常规体且不大于刻度。达可读下限则重排。分类键默认 3 × 3 mm，定量键沿用主图映射。图例抢眼即返修。

新数据做[读图复核](references/design-precedent.md#新数据的读图复核)。正式绘图读[执行合同](static/core/execution-contract.yaml)和[门禁](references/figure-execution-gates.md)。在项目 `work/<任务>/` 执行 `biofigure prepare request.yaml --output preparation.json`（`scripts/prepare_figure.py`，Python 3、PyYAML）。缺关键输入或语义先问。

- **CP0–CP2**　按[证据模式](references/reference-modes.md)核数据、统计和选图，锁定布局、后端与六维目标。R 优先，原生 Python、用户指定或 R 不适用可选 Python。CP2 成功才可开始编码，失败报缺项。
- **CP3–CP4**　编码后、渲染前签发绑定输入、Spec、代码的授权。单图和组图默认只出 **PDF 与 PNG**，仅明确要求才导出 SVG。终尺寸打开两版核字体、坐标、图例、裁切、色义和映射，按[工作流](references/workflow.md)交付图与复算材料。
- **专项**　[推断统计](references/statistics-workflow.md)、[热图格形与注释](references/heatmaps.md)、[配色](references/palette-system.md)、[透明度](references/mark-opacity.md)、[图内文字](references/enforced-execution.md)、[稳定模板独立复跑](references/stable-template-reuse.md)。

**逐关通过 CP1–CP4，CP2 起逐关报进度。** 仅按要求展示草图。缺测留白，保留零值。禁小标题、缺值占位、底纹、背景网格、重复图例、过大空隙和堆叠小字。返修重审。

## 反馈与复用

问到上次用过的图，先用 `biofigure gallery recent` 查图卡 ID。使用记录不计入偏好。终稿与参考并排复核。按[反馈学习 agent](agents/feedback-learning.md)限定 Benchmark 和迁移范围。每次出图留本机配色候选，明确喜欢或否决才计票。按要求收藏。非 global 包带 `figure_family`，task 仅当次。明确接受后用 `biofigure feedback accept --id --quote --source --artifact` 记录原话及哈希供 `publish` 引用。否决做法用 `constraint: "avoid"` 保留原话，否决参考用 `biofigure gallery reject <ID>` 排除。核验与用户验收分记。
