# 聚类树＋饼图矩阵 | Clustered pie-chart matrix

Su et al., *Nature Communications* (2024), [Fig. 4A–B](https://www.nature.com/articles/s41467-024-48117-3/figures/4). DOI 10.1038/s41467-024-48117-3. This recolored reproduction uses the published page 9 vector geometry. Attribution to the [CC BY 4.0 article](https://creativecommons.org/licenses/by/4.0/).

- 行表示 25 个数据集，列表示 11 种方法。A 是 Nanopore，B 是 PacBio。复现沿用原图顺序，树端和各方法列共用同一横坐标。
- 扇区用圆弧角度恢复五类比例，独立用填充路径面积交叉检查，最大差异约 0.19 个百分点。右侧面积图例的直径满足平方根缩放，圆面积按每个数据集行内的最大圆归一。读者可比较同一行的方法相对事件数；绝对计数和跨行总量无法由圆径确定。
- 聚类树直接恢复 10 道发表合并分支，保留叶序、拓扑和相对显示高度。本次未重新计算聚类距离。
- `fig4-pies.csv` 提供行列、平台面板、方法、五类比例、相对事件面积和 PDF 测量坐标。比例字段为 0–1。 `fig4-tree.csv` 每个合并分支四个点，另保留原始 PDF 坐标。
- 固定输入已复跑。适合展示每格有多类组成，同时需要保留总量相对差异的矩阵。换数据时先验证每格组成和为 1、面积归一化基准及聚类树叶序。

Run `Rscript draw_fig4.R fig4-pies.csv fig4-tree.csv .` with ggplot2, cowplot, ragg and Arial. The script exports the PNG and vector PDF.
