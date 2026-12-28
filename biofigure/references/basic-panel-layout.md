# 基础图的组图做法

- **共享分类图例**　先合并各面板实际出现过的组别，再固定标签、顺序与颜色、线型或点形映射。缺测组在相应面板留空。先为图例在底部或侧边预留紧凑槽位，再按终尺寸检查键的数量和顺序。ggplot2 用命名色值和统一的 `limits`／`breaks`，patchwork 收集后核对实际图例键。[ImmunoStruct 组图代码](https://github.com/ChenLiu-1996/figures4papers/blob/main/figure_ImmunoStruct/plot_bars.py#L26-L59) · [ggplot2 分类比例尺](https://ggplot2.tidyverse.org/reference/scale_manual.html) · [patchwork 图例收集](https://patchwork.data-imaginist.com/articles/guides/layout.html#controlling-guides)
- **标签留在读者最需要的位置**　面板对齐、标签所指对象一致时，可将重复的组名放到组图外侧对齐显示。需要读取个别精确值时，选少量直接标注，柱图或点图按误差线上界和文字高度留空间。线图可在曲线端点留槽标组名，密集或交叉时使用共享图例。按当前终尺寸确认标签能唯一指向对象。[分组柱图源码](https://github.com/ChenLiu-1996/figures4papers/blob/main/figure_CellSpliceNet/plot_comparison.py#L103-L128)
- **同色仍可区分**　同一组内的条件需保留关联时，可用同色加线型、点形或稀疏纹理区分。柱形纹理只在终尺寸能辨认且不遮蔽描边、误差线或数值时用，图例也要显示该编码。[CellSpliceNet 消融图源码](https://github.com/ChenLiu-1996/figures4papers/blob/main/figure_CellSpliceNet/plot_ablation.py#L43-L75)
- **轴距对应数据**　以柱长表达大小时保留有意义的基线，常规原始量柱图用零基线。只比较窄范围差异时可用点或点区间。时间、剂量等连续量按真实数值排坐标，等宽槽位用于按类别展示的采样条件。[上游等距类别轴示例](https://github.com/ChenLiu-1996/figures4papers/blob/main/figure_VIGIL/plot_ablation.py#L49-L66) · [ggplot2 柱图基线说明](https://ggplot2.tidyverse.org/reference/geom_bar.html)

**前后对照复核**　同一纵变量固定两版的纵轴范围、物理绘图区高度和汇总口径，图例另占版位。终尺寸检查时选一处读数和一处缺测，核对两版与绘图表一致。连续时间的变化速率按实际时间差核对。曲线用端点文字、线型或点形区分时，另看实际灰度导出能否辨认。
