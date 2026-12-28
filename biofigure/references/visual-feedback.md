# 历史视觉反馈实验（已停用）

2026-10-25撤下FigMirror启发的独立实现：同一芦苇图各3次冷启动对照，增强组未稳定提高质量，出现修图白底遮挡相邻面板。计数、枝长、字号等保留指标未覆盖实际可见性，不能保证局部修图没有破坏全图。

当前任务使用正常BioFigure流程：参考分析、fresh prepare/CP2、原生绘图、科学/统计/字体/热图检查与最终PNG/PDF实际审查。新任务不使用`visual_feedback_profile`、`visual_feedback_contract`或`visual_feedback_receipt`；当前入口明确拒绝这些旧字段，不能删掉旧校验后沿用历史PASS。

历史实验、图稿、测量及回执保留原字节。原实现冻结在项目`work/2026-10-25-phr-figmirror-ab/skill-frozen/`；旧合同仅由其冻结运行时复核。`scripts/visual_feedback.py`仅保留历史实验脚本所需的库函数，CLI已停用。当前核心变化使旧preparation哈希失效属预期；新任务重新准备，禁止批量改旧回执哈希。

证据入口：项目`results/tables/phr-figmirror-ablation-20261025.json`。仅一图小样本、模型评审，不能据此推断FigMirror原系统整体无效。视觉测量等想法可在独立实验中继续测试；经新输入和质量/耗时对照证明有益后，再决定是否接回日常流程。
