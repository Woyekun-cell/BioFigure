---
name: biofigure-layout
description: Assemble existing biological figure panels into a manuscript main figure or revise their layout for Nature, Cell, Science, Nature Genetics or Nature Methods. 科研主图拼版、期刊组图、面板重排与终尺寸审图。
---

# 科研主图排版

由 BioFigure 在组图时调用。接收已有面板或已选定的面板 Spec、正文想让读者完成的比较、目标刊物与投稿阶段。只给期刊风格时，按风格草案继续；进入交付阶段再核刊物规格。用户只问排法时，返回具体到面板的方案。

1. **先定读法。** 用一句话说清读者看完应能比较什么。给每个面板保留源文件、ID、主要读数、单位和方向。确认哪些是同一批对象、同一坐标或同一视野。优先沿用已有 Spec；暂缺的配对关系先按独立图安排，只有改变科学含义且无法从输入查清才问。
2. **选构图。** 从[逐图学习记录](references/main-figures.md)按证据关系选相近条目，运行时可在该文件内搜索栏目或关系词（例如“定位放大”），只读匹配行。横比方法用等宽数据区；概览接局部用定位框和同一对象 ID；连续样本轨道按共同键排序；代表图与总体统计相邻，二者写清各自的样本范围。输入缺少适配条件就换构图。目标期刊只决定版心和交稿约束，见[五刊规格](references/journals.md)。
3. **落到版面。** 在原有 Spec 内记画布宽高（mm）、面板 ID → 槽位、阅读顺序、可共享的图例/坐标、需要保留的比例尺。有条件并列时优先用行列侧标。遵循[BioFigure 版面规则](../../references/layout.md)：所有图禁图内小标题，编号与图注对应；量实际绘图区、标签和图例的距离。等宽外框不能保证坐标轴对齐。裁切限无内容的外边距，保留原始视野、坐标和比例尺。
4. **按原后端装配并审图。** 有源代码时调整图本身的面板、字体和图例，R 用 grid/patchwork，Python 用已锁定的后端。已有裁好单页 PDF 可用[毫米拼版工具](references/assemble.md)。保留独立色标的单位、范围和变换；复查任何缩放后的字号与物理比例尺。正式图沿用父 Skill 的 [CP2–CP4](../../references/figure-execution-gates.md)。打开当次 PDF 和终尺寸预览，核对图注顺序、截断、间距，再沿预定比较读一遍，自行修完可判断的问题。

同一蛋白的[结构面板](../../references/protein-structure.md)比较样式时，复用相机、尺度和链色语义。并列同规格 PDF 可声明 [equal_panels](references/assemble.md) 实测页框与重复间距。逐图核查主体尺度及标注遮挡。

**调用示例**　“用 BioFigure 把这些已经画好的面板排成 Nature Methods 正文主图。要能直接看出同一视野下三种方法的差异，下面接总体性能。”
