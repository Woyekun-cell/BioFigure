# 按图型描边

组合图逐层检查主图、侧图、嵌图、注释和共享图例。同类元素保持一致。树枝、对齐线和密集连带不重复勾边。仅对有密度或语义限制的图层豁免。

新绘或迁移数据时，在原脚本副本里先看实际填色、透明度和背景，再决定轮廓。默认装饰性边线只用黑（#000000）、灰（#808080）、浅白（#F5F5F5）。一般先试灰，极浅填色需要明确轮廓时用黑，深色填充或暗背景可用浅白。热图优先灰或浅白极细线。按实图对比度在三者间切换并微调线宽。

R 和 Python 的 `bf_outline(mark, palette, background)` 按当前图层色板的平均明暗和背景选一种中性色。传实际颜色列表，连续渐变用代表色，图例复用该层结果。未传色板时按背景选灰或浅白。实看最浅、最深和最小元素，若边线突兀或融入填色，用 `edge` 覆盖并调整线宽。连续量共用一种边色，不随每个观测值改变。用户指定样式、原样复跑和用边色编码的变量优先。下表为起点，按最终尺寸检查并微调。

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
