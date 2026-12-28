# 点线与填充的视觉层级

初绘采用清晰边缘和有层次的填充。以下为 BioFigure 起点，按终尺寸、数据重叠和参考来源调整。证据见[十篇记录](../atlas/mark-opacity-study-20261013.json)。淡色不能证明透明度。

| 图层角色 | 起始alpha | 处理 |
|---|---:|---|
| replicate-point | fill .77，edge 1 | 少量样本 shape 21，stroke .18，逐点可辨 |
| hollow-point | fill 0，edge 1 | 来源/语义适合时保留清晰外圈 |
| dense-point | .30 | 重叠点起步 .12–.55，缩小点径；密集UMAP不全加黑环 |
| individual-line | .28 | 个体轨迹起始线宽 .28，保留轨迹间隙 |
| summary-line | 1 | 不透明，汇总线、拟合线或主要轨道的起始线宽 .68 |
| uncertainty-band | .18 | 区间带 .10–.25，先画底层，定义区间类型 |
| distribution-fill | fill .38，edge 1 | 箱/小提琴/密度填充 .20–.50，轮廓起始线宽 .20 |
| bar-fill | fill .87，edge 1 | 柱体填充 .65–.90，细边 .21 |
| continuous-bubble | fill 1，edge 1 | 连续色含数值时保色标。每张图按数据设面积映射，按密度和终尺寸定上限，与大小图例共用一套映射 |

小样本、稀有群体和关键标签保持可辨；高密度叠加不当经校准的密度估计。热图/连续量色标、文字、轴、误差线与比例尺默认不透明。连续色例外须统一alpha、同步图例并说明原因。禁止装饰光晕。

## 按图型描边

组合图逐层检查主图、侧图、嵌图、注释轨道和共享图例，同类元素粗细一致。豁免只限该层，面板边框不能替代图元描边。

- 树＋气泡矩阵＋排名条分别描节点、气泡、柱与图例，保留树枝和对齐线型。
- 聚类热图逐格极细描边，分组色带描连续组外缘。侧柱、箱体、小提琴和样本点各自描边。
- 环图、基因组图和网络图分别描扇区、径向柱、基因箭头、节点及分组块。密集带、树枝和连线不重复勾边。

新绘或换数据时在脚本副本按实际填色、透明度与背景选边。装饰边只用灰（#808080，首选）、黑（#000000，极浅填色）或浅白（#F5F5F5，深色填充或暗背景）。热图优先灰或浅白极细线。

R 与 Python 用 `bf_outline(mark, palette, background)` 按平均明暗和背景选色。传实际色板或渐变代表色，未传时按背景选灰或浅白。连续量整层共用一种边色，图例同步。实看最浅、最深和最小元素，对比不当用 `edge` 覆盖并调整线宽。用户指定、原样复跑和语义边色优先。

| 图元 | R 的 bf_outline 参数 | 处理 |
|---|---|---|
| 普通柱、分组柱 | bar | 每根柱独立描边 |
| 堆叠柱 | bar | 分段无边无缝，按实际堆叠范围叠加一层透明填充的整柱外框，百分比柱先归一化 |
| 饼图、环图 | pie | 沿扇区轮廓描边，极窄扇区减细 |
| 小提琴、箱线、其他填充多边形 | violin、box、polygon | 描外缘，保留内部统计标记 |
| 散点、气泡、网络节点 | point、bubble、node | 用可填充点形，保留面积和颜色映射 |
| 热图单元格 | heatmap | 逐格用较轻的同调细线，ggplot2 linewidth=.10，ComplexHeatmap rect_gp 用 lwd=.28，Matplotlib pcolormesh 用 linewidth=.21 pt。密集矩阵再减细并检查摩尔纹 |
| 分类色块 | legend | 每个色块独立描边，含堆叠柱图例 |

图例沿用图元形状及边色。点径图例保持圆点和原大小映射。不要给整个图例、图例背景或连续色带各级套黑框。透明度只施加到填充。密集散点在成图尺寸下若边线遮色，减细或省略并同步图例。折线、误差线、置信带不额外勾边。

- ggplot2 用 `do.call(geom_col, c(list(width=.72), bf_outline("bar", palette)))`。点用 shape 21–25，将类别映射到 fill，边宽用 stroke。堆叠色块图例可用 `guides(fill=guide_legend(override.aes=bf_outline("legend", palette)))`。
- Matplotlib 用 `ax.bar(x, y, **bf_outline("bar", palette))`、`ax.pie(values, wedgeprops=bf_outline("pie", palette))` 或 `ax.scatter(x, y, **bf_outline("point", palette))`，自定义图例句柄也要同步。
- 导出后实看图元与图例，检查细边清晰、堆叠无内部黑线、最小点仍能辨认填色。

## 编码与合同

`bf_mark_style(role)`读取起点；`bf_fill_alpha()`只改填色。`alpha=NA_real_`保留颜色内alpha，避免`geom_point(alpha=.7)`同时冲淡外圈。

```r
style <- bf_mark_style("replicate-point")
geom_point(aes(fill=stage(group, after_scale=bf_fill_alpha(fill, style$fill_alpha))),
           shape=style$shape, colour=style$colour, stroke=style$stroke, alpha=NA_real_)
```

新点/线/面积图编码前在Spec填写`mark_style_contract`，按实际图层编号列出role与采用alpha；偏离写`override_reason`，`design_target.marks`解释来源观察与调整。数据图层全部纳入；轴/文字/误差条独立核验。

```yaml
mark_style_contract:
  policy_id: layer-role-opacity-v1
  layers:
    - {layer: 1, role: replicate-point, fill_alpha: 0.77, edge_alpha: 1}
```

Spec校验器核合同；`bf_render_png()`导出前核实际built图层。支持point/line/path/segment/curve/ribbon/violin/box/density/bar；Smooth等复合几何须拆成线+区间，专用结构走对应renderer审查。连续色气泡校验保持fill=1；例外需专项核实际色条，布尔声明不能代替测量。归档Spec保留原验证范围。Python用独立RGBA facecolors/edgecolors。

终尺寸核点数、最小点、细环、主线/个体线、区间遮挡和图例。白底/灰度/色觉模拟及最终PDF重新审阅，不靠删点或加无意义标题改善图面。

技术依据：[ggplot2 alpha](https://ggplot2.tidyverse.org/reference/aes_colour_fill_alpha.html)、[stage/after_scale](https://ggplot2.tidyverse.org/reference/aes_eval.html)、[Matplotlib RGBA](https://matplotlib.org/stable/gallery/color/set_alpha.html)。
