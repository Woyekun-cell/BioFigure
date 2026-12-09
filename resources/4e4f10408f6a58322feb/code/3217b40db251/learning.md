# 分组气泡矩阵＋同行排名条 | Grouped bubble matrix with aligned rank bars

**来源**　Wang 等，*Nature Communications*（2026），[Fig. 2a](https://www.nature.com/articles/s41467-026-73055-7/figures/2)，DOI 10.1038/s41467-026-73055-7。绘图结构参考作者公开的 Fig2 notebook，绘图 CSV 使用 `vertical_cite.xlsx` 的评分、排名、模态支持与耗时，以及期刊 Source Data `fig_2_a` 的双侧 P 值与符号。作者仓库使用 MIT 许可。

## 可以复用的设计

- 隔行浅灰底贯穿全部轨道，帮助读者跨栏追踪同一方法。表头分两级；气泡与圆角方块共用深色描边，小图元收细描边，排名条适当加厚。缩到终尺寸检查图元间距和文字层级。

- 一次确定方法行号，左侧模态标记和四组排名条、中央四组评分气泡、右侧显著性与耗时都复用这套行坐标。改组、筛方法时先检查键唯一性，再生成各轨道。
- 气泡与圆角方块用相同的物理尺度，色相区分指标。大小和明度是各列内部的相对尺度，跨数据集比较绝对得分应直接读 CSV。排名条用共同的 0–15 尺度，条越短平均名次越靠前。
- 保留作者 notebook 的显示顺序。四个评分块和耗时块中，显示的第 5、6 列取 GitHub 表的第 6、5 号字段。显著性符号依据发表版单独校验。scMM 的 ACC 在 GitHub 表写作 `ns`，论文图和期刊补充表均为 `**`（双侧 P ≈ 0.00119）。四个自身比较格留白。
- 适用于多指标、多数据集、共同行键的方法比较。增加列时应先核末端列的文字和图元间距。直接复跑已验证，跨机器和新研究数据迁移尚未验证。

## Replay

Run `Rscript draw_fig2a.R fig2a-plot-data.csv .` with ggplot2, funkyheatmap, ragg and Arial. The CSV uses author workbook column names for score, rank, runtime and modality, with published two-sided P values and significance symbols from the journal workbook. The same R script exports the PNG and vector PDF.

Source notebook and workbook are linked in the Gallery card. This study redraw covers Fig. 2a and uses the reported benchmark summaries.
