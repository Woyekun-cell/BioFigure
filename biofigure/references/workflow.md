# 每次绘图

模式：`standard` 做完整科学与布局检查；`publication` 加四 Critic；`reference-guided` 先蒸馏证据；`reproduce` 保持原图语义；`maintenance` 才可改 Pattern 库。全程写 checkpoint ledger。

0. **情景与选图**：按 [语义与情景理解](semantic-context.md) 实查数据，以事实、假设和未知构建研究情景；先筛可用图型，再比较候选。只咨询选图时到此交付，不进入渲染门禁。
1. **CP0–CP1**：确认问题、实验单位、样本映射、矩阵层、变换、缺失/零值、统计、方向、单位和尺寸。关键科学语义无法安全推断才问用户；未知项不补造。
推断任务在CP0–CP1按 [统计流程](statistics-workflow.md)确认分析意向、计划对比和校正家族；Design Spec携带统计合同。需要计算时先生成并核验结果表，再映射标注；未明确的目标不默认运行。
2. **路由**：确定 task、message、density、primitive；检索 Pattern 并核对 Renderer。常规图 R 优先，AnnData/Scanpy 等明确例外用 Python。
3. **图级证据**：从 `atlas/top-journal-corpus.yaml` 检索 1–3 个同任务案例。task/pattern 无命中即 `evidence_gap`。publication/reference-guided 模式继续检索原论文并按维护流程入库；普通模式可按出版合同作图，但须声明证据缺口。
4. **CP2**：Figure Design Spec 按首轮布局合同锁定层级、编码、图例、尺寸、Renderer、Critic targets 与各槽位；验证通过才写代码。
5. **渲染**：真实数据或同维度模拟数据，独立单图；纯白、Helvetica/Arial、无冗余标题。密集数据层可栅格化，文字与关键标注保留矢量。
6. **CP3**：actual inspection 按目标尺寸打开 PNG；核对 bbox、裁切、缺字、字体、图例、白底、计数与色阶。失败则对象级修改并重画。
7. **CP4**：Scientific Critic 永远运行；publication 加 Visual、Publication、Anti-AI。Critic、QA、格式、哈希均 PASS 才交付。

交付代码、图、图注、Spec、QA、哈希、inspection、Critic 与 ledger。组图只装配已通过单图。

## 按变更范围复核与收口

日常使用已有单图入口，先完成一次输入/关系与必要统计核验，再将数值、字体、遮挡、配色和最终PNG/PDF检查合并一轮。硬缺陷修复后复核；全部必要检查通过即交付，无硬缺陷不继续润色。模板新增、算法变更或明确要求重复性资格时，才运行相应独立复跑、迁移或压力验证；不把完整基准批次当作每次绘图默认入口。

- 数据、统计、单位或映射改变：重核受影响的科学契约、分析和设计，再完成本次准备、CP2、渲染及最终检查。
- 只换色：输入与分析绑定未变时复用已验证结果和布局；更新配色/Spec及授权，重渲染后检查颜色语义、对比度及当前PNG/PDF，不重算无关统计。
- 只改文字、字体或布局：复用未变的分析；重新测量边界、准备、授权、渲染并核查受影响的最终尺寸与全部交付硬项。
- 登记文字、链接、路径整理或归档：只检查受影响的链接、文件身份和绑定；图、输入与实际渲染源码未变时不重画。绑定变化使旧记录不能用于当前验收时，另列迁移状态，保留原验收范围，不循环重画补PASS。

一次实际重渲染必须使用新的授权和审阅绑定，即使PNG字节相同也不能复用旧审阅。已通过检查不因无关整理重复执行；以上规则不跳过关键语义澄清、科学检查、CP2或当前成图审查，也不预设尚未测量的提速比例。

## 图库参考交接

选定后执行 `biofigure find --cards --case-id ID --handoff --reuse-dir 新目录`。先读原脚本和输入，核字段与连接键，优先让新表适配原绘图层。CP2 在 gallery_review 内给 reuse 和 adapt 填写脚本中真实的绘图行 source_line。adapt 另填 field_mapping。已有代码却选 independent 时写 independent_reason。禁止用缩略图代替已登记的代码。

CP0 默认从 Gallery 找最贴合当前数据的案例，记录图卡 ID 和理由。用户指定图卡或原图时优先使用。需求存在会改变结果的分歧、用户要求自己选或核心材料缺失时，发会话通知。先评估当前数据的字段、尺度和分组是否适用。

在绘图请求中写 `gallery_reference_id` 和 `gallery_handoff`。后者含 `catalog`（本地 gallery.json）、`figure`（该目录中图卡登记的成图或缩略图）、`code` 和 `data`（本地文件绝对路径列表）。用 `biofigure find --cards --case-id <ID> --handoff` 输出已缓存的交接字段，按同一 ID 补齐未缓存的资源。资料未取得时在 CP2 写明缺项与原因。任务本身使用的数据仍在当前渲染凭据单独绑定。

CP2 在 `reference_evidence.gallery_review` 填 `gallery_id`、`figure_opened`、`decision`、`code_observation`、`data_compatibility`、`design_reason`。决策可选 `reuse`（直接复用）、`adapt`（借结构改造）、`independent`（另做方案）。说明看过的脚本具体图层、数据映射、保留与改动依据。缺已登记的代码或数据补 `code_unavailable_reason` 或 `data_unavailable_reason`。直接复用时，渲染授权须包含配套代码。原创模式的 `design_precedent.strategy` 使用 `gallery-reference`，并保留四项具体设计观察。CP2 核对 ID、图、脚本和数据的当前哈希，再放行正式渲染。
