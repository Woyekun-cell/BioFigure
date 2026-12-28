# 绘图执行门禁

任一步失败，只交诊断或预览。

1. **待选参考先定位图码；指定原图复现直达原面板、作者代码和输入。** 从Skill根运行`prepare_figure.py`；未选图时，原创回执`design_discovery`记录`reference-first-v1`、PUBLIC候选、`optional_archive_search`及`locked_template_search`。原创免DOI/私人档案，不免此门；指定原图复现走来源锁；已选图卡用 `gallery-reference` [绑定](workflow.md#图库参考交接)成图、代码和示例输入，跳过重选和论文查找，其他来源按所采用的合同绑定。材料缺失不得偷换模式。
2. **设计门，未通过禁止写绘图代码。** 来源模式还须打开原尺寸参考和源码/方法卡，按原证据合同绑定。原创按[模式合同](reference-modes.md)写policy_id、策略及structure、code、data_mapping、adaptation四项review；typography、legend_and_layout可选但须有效。`reviewed-reference`绑定完整files及实际读图/读码观察；`packaged-replay`锁实际renderer。`pattern-fallback`逐项说明PUBLIC候选拒绝理由，可选库汇总于fallback_reason。公共runner不自称看图。
3. 完整写`reference_analysis`与六维`design_target`，核面板、映射、拓扑、层级及专用包职责。命中锁定模板按[稳定复用](stable-template-reuse.md)绑定本次复跑、候选与哈希。原创可在受支持family内声明`CUSTOM-`图型，须定位所用案例并完成科学和视觉审查。按当前数据适配；正式渲染前必须通过`validate_design_spec.py`。
4. `output_size`按内容密度确定：低密度1–2面板用单栏89–90 mm；中密度、3面板或长标签用1.5栏120–136 mm；高密度或≥4面板用双栏180–183 mm；常规高度≤170 mm。非标准尺寸须写期刊/用户依据。画布、密度、留白和字号一起锁定，禁止放大画布掩盖拥挤。
5. `font_contract`列出最终尺寸的axis、title、legend、strip、annotation、panel label；普通文字≥5 pt，<6 pt须有依据。R用`bf_render_png`，Python Matplotlib Figure用官方`figure_style.py::bf_render`验证Design Spec尺寸、栏宽和缩放后字号；两者均消费绑定当前脚本、输入、Spec和helper的一次性授权。复现原图需保留更强字号层级时，显式填写schema中的`source_typography_contract`，绑定已查看原图哈希、各角色依据和比例上限；仍须检查实际PDF字号、可读性及碰撞，不得隐藏大字或虚填规格。
6. 打开最终PNG及所需PDF；复现图并排比原图。数据标记必须有语义彩色，黑白终图或仅装饰有色记REVISE；逐项查结构、配色、图文比例、文字位置、重叠、裁切、面板对齐、点径与线宽。复杂组合按中心线/轨道对齐，先给图例留位。重绘后旧检查失效。
7. 逐字核画布直到最底边。caption/footer/脚注、样本设计、处理日期、方法与筛选阈值段落全部移图外，科学正确也禁止；AI备注/内部状态同样移出。白名单/标题授权不豁免。CP4必须记录`footer_absent`实际观察；发现记`footer_text=true`与`unrequested_text=true`，REVISE后重画重审。正常轴/图例、面板内紧凑n与P/q可保留；见[文字硬门](enforced-execution.md#图内文字)。
8. `validate_checkpoints.py`全PASS才交付。CP4始终执行完整publication与领域审查；原创填`design-quality`、来源模式填`reference-quality`，两者均保留hierarchy、geometry、palette、typography、marks、annotation六维及相同证据阈值。CP4须human/model评审；自动检查不可单独PASS。渲染回执只证明流程绑定。

## 绑定本轮统计与导出文件

用已有统计结果时，`statistics_plan.mode` 填 `existing`。签发授权时用 `--source` 传入 `statistics_plan.source.path` 对应的统计表，并在渲染的来源清单中保持相同顺序。Spec 内的相对路径从 Spec 所在目录解析。换表后重新核对结果、设计与授权。

R 保存 `receipt <- bf_render_png(...)` 返回的回执。导出本轮的 PDF、SVG 或 TIFF，关闭图形设备并完成嵌字等处理后，在审图前调用 `bf_bind_exports(receipt, c(pdf_path, svg_path))`。只传本轮实际产生的文件，例如仅附 PDF 时用 `bf_bind_exports(receipt, pdf_path)`。PNG 已在回执中。Python 入口自动登记同轮导出，支持 PNG、PDF 和 SVG。

CP4 将交付清单逐一与 PNG 渲染回执中的 `exports` 核对，包含格式、路径和 SHA-256。旧 R 回执缺少 `exports` 时可使用对应的 `<文件名>.export.json`，例如 `figure.pdf.export.json`。其中 `artifact` 必须绑定本文件，`source_png` 必须绑定已审 PNG，若含 `authorization_id` 也须相符。缺证据时重新导出和审图。更新回执后须绑定新哈希，每个交付格式都要打开复核。

基准规则见[协议](benchmark-protocol.md)、[判定](benchmark-case-method.md)与[审阅](benchmark-review-operations.md)。
