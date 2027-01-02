# 绘图证据模式

`reference_mode`绑定请求、回执、Spec、授权和CP4。各模式均通过科学、统计、字体、尺寸、配色、文字、方格及实图审查。

- `original` 适用于新画和已选图库图卡换表。未选图才检索，已选图直接审阅成图、绘图脚本和示例数据。免 DOI、作者数据和私人档案。图库来源链接仅存档。
- `reference-guided`：采用已查看来源的视觉或方法设计。绑定来源图及采用、拒绝、适配依据；来源可为论文、官方包文档、教程或用户附件。教程记录官方URL和版本，不能编造DOI。采用的原代码、输入或已验renderer按其合同逐项绑定；新primary-source-lock须显式写reference_mode、primary_source.kind和adopted_roles，至少哈希figure_asset并记录原尺寸查看，采用代码/数据时绑定对应角色及数据映射；package-docs/tutorial记录URL和version，user-reference记录attachment_name。未标模式的旧锁保持原三角色要求。候选推荐本身不使缺失的私有档案成为本次必需输入。
- `reproduction`：显式`operation: reproduce`自动进入本模式；要求来源、原图、代码、输入及逐panel映射所支持的复现范围。缺失材料必须记录，并阻止相关复现/资格声明。不得改标`original`绕过来源真实性。

`primary_source`、`learned_method_id`、`reusable_case_id`与`original`冲突；来源/复现沿用其绑定及资格边界。

可编辑机制图、科研插图及图形摘要的一比一复现或返修，按[图片转可编辑](../skills/biofigure-mechanism/references/editable.md)统一执行，并核对[对象清单](schematic-mechanism.md#可编辑对象重建)。混合图中的数据面板仍逐项核实来源和数值。

## 写代码前的发现与审阅

指定复现来源时，`prepare`直达原图、作者码和输入；CP2核来源锁。点名复用按其合同。原创`design_discovery`须含`policy_id: reference-first-v1`、`candidates`、`optional_archive_search`及`locked_template_search`；私人档案可缺失。来源/复现继续原证据合同，不强加这两个原创新字段。

原创Spec的`reference_evidence.design_precedent`必须写`policy_id: reference-first-v1`、`strategy`及四项`review`：`structure`、`code`、`data_mapping`、`adaptation`。真实观察简述即可；`typography`和`legend_and_layout`可选，提供时仍须具体有效。字体、字号比例、布局及小热图方格的正式检查始终保留。以下前两种策略选回执中的`candidate_id`，完整绑定其图、代码、metadata、provenance的`files`（路径、角色、SHA-256）。

- `reviewed-reference`：打开原尺寸参考图、读对应代码；`inspection.figure_opened`与`inspection.code_read`须记录真实查看与读码观察。按当前数据独立适配；审阅不等于原图复现。
- `packaged-replay`：公共runner仅可用此策略；绑定并运行包内实际renderer哈希，不自称看过图。不允许据此给任意新脚本放行，代码改变须重新审阅及授权。
- `gallery-reference` 按[图卡交接](workflow.md#图库参考交接)绑定 `gallery_reference_id`、`gallery_handoff` 和 `gallery_review`。其他检索记 `SKIPPED`。核实脚本读入新表并复用绘图层。
- `pattern-fallback`：检索后无可用候选时，保留`selected_pattern`，不选`candidate_id`。`rejected_candidates`逐项说明PUBLIC候选的拒绝理由；可选学习库与锁定模板的不适配情况可汇总于`fallback_reason`，不机械重复逐条填写。零命中如实记录，阅读适用Pattern与代码；不得省略案例定位或绕过明确来源/复现。

原创保留真实`preparation_id`、完整`preparation_request`、`selected_method_case_id`和`retrieval_query`，不伪填atlas/primary_source。`reference_analysis`完整拆解面板、元素、映射、拓扑及专用包职责；`design_target`六维写观察、实现和差异理由。

案例检索、读图读码或记录不适配理由后，可在`work/`写探索代码与草图；这些不构成正式交付或PASS。`code_gate`和`pre_code_gate`继续表示正式renderer准入。正式渲染前，CP2所有模式验证完整Spec和真实回执；原创验证`design_discovery`、`design_precedent`，来源/复现继续原证据字段与绑定。授权时重验候选与实际文件哈希。

原创可用`CUSTOM-`加字母/数字开头的名称（其余字符限字母、数字、下划线、短横线），在已支持的`figure_family`内声明新图型。request、Spec及回执须一致，不写入公共Pattern索引；仍先定位案例和代码，不能继承图库资格。该通道不适用于来源/复现，不豁免字体、字号比例、小热图、统计、文字或最终审图。

## 最终审美与兼容

CP4执行完整publication及领域审查。原创用`design-quality`，来源用`reference-quality`；均保留hierarchy、geometry、palette、typography、marks、annotation六维当前终尺寸观察。实际打开PNG及所需PDF，自动检查、回放和哈希不代替human/model审图。`quick-png`仅PNG；`paper-pdf`须PDF及PNG预览。

模式或绑定不一致拒绝，旧资格不升级。来源学习、运行、视觉复现、迁移、用户验收分别记录。

## 测试范围

`run_public_tests.py --profile public`执行公开测试；私人档案项按`tests/archival-tests.json`记`NOT_RUN`，不计PASS。`archive`或`all`另跑来源重放；公开测试通过不等于原图复现或用户验收。

原作者renderer未公开时，按[独立复现合同](independent-source-reproduction.md)绑定原数据、代码检索审计与panel映射；不能冒称执行原作者renderer，也不豁免常规质控。
