---
name: biofigure
description: Use when choosing a suitable chart from biological data, designing, drawing, reproducing, reviewing, or revising research figures; 根据生物数据判断适合的图型、按数据选图、设计、绘制、复现、审查或修订科研图。
---

# BioFigure 3.9.4

每个新会话首次运行 `biofigure update --notice`。有通知就转述变化和升级入口，继续任务。未入 PATH 用 `bin/biofigure`，Windows 可用 `python <Skill根>/bin/biofigure`。

## 图库与本地缓存

新安装首次执行 `biofigure find --cards --query "图型 + 图层"` 或打开桌面图库时自动同步索引。在本机筛选，最多展示三张预览。同时检索多个独立图型时，在同一条命令中重复传入 `--query`，按返回的 JSON 数组逐题选卡。选定后用 `biofigure find --cards --case-id ID --handoff` 获取该卡的配套脚本和数据。用 `--reuse-dir 新目录` 复制后再改。离线要求加 `--offline`。已有维护者完整安装沿用本地流程。只有用户明确要求全量离线图库时才运行 `biofigure gallery-sync --download-all`。详见[缓存与更新](references/personal-gallery.md#缓存与更新)。

## 按请求开始

[BioFigure Agent](agents/biofigure.md) 读数据、选色、记偏好。组合图优先同轴叠加。批量用 [batch](references/batch.md)。

先定位 Skill 根目录。在项目用 `biofigure` 或 `bin/biofigure`。按要求运行 `biofigure update`。用 `request_user_input_async`，等待时并行准备。

| 请求 | 入口 |
|---|---|
| 蛋白设计、结构比较、密度、多视角、复合体组装 | 进入[蛋白设计专家](agents/protein-design.md)，用 `biofigure protein --request "绘图目的"` 匹配结构证据、相机、配色和组图方法。 |
| 蛋白结构、对接图、互作放大 | [biofigure structure](references/protein-structure.md) 默认 Baker，锁视角。 |
| 机制图、图形摘要、科研插图 | [机制图子 Skill](skills/biofigure-mechanism/SKILL.md) 按证据用 ImageGen 生成并逐边审图。复刻或转可编辑联用 **Scientific Illustrator** 与 **cell_su7**，[对象编组](references/schematic-mechanism.md#可编辑对象重建)后用 `biofigure check-objects` 并试移。 |
| 咨询或指定图型 | 读[数据语义](references/semantic-context.md)后预览。只问建议则止于选图。 |
| 已选图卡或同款换数据 | 按 ID 走第 2 步。 |
| 首次复现指定原图或论文面板 | 用目标图、作者代码和输入[锁定范围](references/reference-modes.md)。 |
| 主图拼版 | [期刊排版](skills/biofigure-layout/SKILL.md) |
| 修改或审图 | 核当前图、Spec 和[变更范围](references/workflow.md#按变更范围复核与收口)。 |
| 图库维护 | [归档](references/personal-gallery.md)图、代码、输入。发布后[同步本机](references/personal-gallery.md#缓存与更新)。 |
| 个人收藏、星标 | [本地 gallery](references/personal-gallery.md#日常命令) |
| 两组时间响应试画 | `biofigure preview-time` |

## 先理解研究，再选图

有单表时用 `biofigure agent plan --input 绘图表.csv --request "原始科研问题和审美要求"`，已知的单位、分组和采样设计一并传入。快速查卡可用 `biofigure find --cards --input 绘图表.tsv --query "科研问题"`。先看缺项，再核对首选的字段与图层。同类候选可参考本机星标，明确约束优先。

点名图型时核数据，用 `biofigure find --cards` 实看并择优。指定原图则直接核对。需要用户选择时，发最多三张预览及首推，提问后继续独立准备。选定后按[图库参考交接](references/workflow.md#图库参考交接)核图码和数据。

## 启动与模式

先定位 Skill 根，读`static/core/execution-contract.yaml`与[绘图门禁](references/figure-execution-gates.md)。[证据模式](references/reference-modes.md)贯穿request、Spec、授权与CP4：
- `original`：新画默认；查阅模板与参考代码，按数据设计。无需DOI、作者数据或私人档案。
- `reference-guided`：采用来源/learned/reuse；绑定真实来源、采用/拒绝、适配与renderer哈希。
- `reproduction`：`operation: reproduce`；保留原图、作者码、源数据与panel映射。模式冲突或缺材料时暂停。

查方法档案

```bash
python3 <Skill根>/scripts/find_figure_reference.py --query "图型 + 数据含义 + 科研问题"
```

可按 `--list-types`/`--type` 筛选，以 `retrieve_learned_methods.py --case-id <方法ID>` 查看。原创用 `design_discovery` 与 `reference_evidence.design_precedent` 按[模式合同](references/reference-modes.md)绑定来源、哈希、审阅与适配。缺候选，记依据并走 `pattern-fallback`。锁定模板遵循[复用规则](references/stable-template-reuse.md)。

## 统一执行

请求、回执存现有项目`work/<任务>/`；同主题不另建Project。

**R为主，Python仅候补**：仅用户指定、已有Python原生流程或R无合适实现时选Python，记录原因。Spec前锁定；R失败时若切换，重做Spec、准备、授权与审阅，同等质控。

```bash
python3 <Skill根>/scripts/prepare_figure.py request.yaml --output preparation-receipt.json
```

1. 核问题、实验单位、分组/方向、配对、尺度与缺失；技术重复非独立n。关键语义缺失返`NEEDS_SPEC`；未指定图型先选型，不猜显著性。
2. 审阅参考、确认适配，写`reference_analysis`：面板、元素、映射、拓扑、层级、包职责；`design_target`保留六维。原创不虚填来源；来源/复现绑定原图、代码与输入。首图建`project-style.yaml`，后续绑定哈希、语义色、字体角色与尺寸。
3. 按[布局](references/layout.md)锁最终画布/字号。运行`validate_design_spec.py <Spec> --preparation-receipt <回执>`，成功才可开始编码；预检或CP2失败禁写图代码。编码后、渲染前签发一次性授权；默认R用`bf_render_png()`，Python Matplotlib Figure用[官方`bf_render()`](references/python-rendering.md)消费。授权须绑定实际脚本、输入、Spec及所用helper；其他CLI导出不自动取得正式凭据。
4. CP3打开当前PNG/PDF，核真实字体、终尺寸与哈希；CP4检查字号/位置、碰撞、裁切、对齐、配色与图文比例。原创`design-quality`、来源`reference-quality`均须hierarchy/geometry/palette/typography/marks/annotation六维实际观察。重绘使旧检查失效；自动检查不能替代human/model审图。

按[变更范围收口](references/workflow.md)。输入/统计核验与终稿审图合并一轮，通过即交付。登记、整理路径、归档基准无需重画；输入、绑定或渲染变更须重跑相应门禁。

## 专项硬门

- 推断读[统计流程](references/statistics-workflow.md)，声明`statistics_required`与plan，先诊断/统计后标注；已有P/q保留来源，不为画图重算。
- 首版即[语义彩色](references/palette-system.md)；不同变量用独立配色和色标，有具体含义的两端都标明。柱图默认深细边`#30343B`、0.35mm。点/线/带按[图层透明度](references/mark-opacity.md)分控fill/edge。
- [热图](references/heatmaps.md)：少量物理方格，密集例外须声明；CP3逐slice实测，CP4看当前图。
- [文字](references/enforced-execution.md)：caption/footer/脚注、方法/阈值段落、AI备注移图外；标题授权/白名单不豁免。核到底边，缺`footer_absent`实际观察不交付。

交付保留输入、plot data、脚本/配置、PDF、环境/QC；分别报告科学、执行、视觉、来源与用户验收。旧PASS不迁移；源码学习、固定复跑、原图复现和新输入迁移分别记录，不升级档案资格。

## 个人图库与反馈

[图库](references/personal-gallery.md)与[学习](agents/feedback-learning.md)。反馈仅作建议。
