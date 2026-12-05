# 环状聚类树＋甜甜圈图

顶刊美图社第 110 期，教程作者 LordRedScience。依据 Pennington 等发表于 *Nature*（2026）的 Fig. 1f 独立重绘，枝条、甜甜圈和外侧 C1 弧线采用蓝绿与孔雀蓝。只读期刊公布的 Fig1f 工作表。其官方分簇表约束叶分组，17 个直接标注取自发表面板。原刊为 CC BY 4.0，仓库中另附有研究数据使用说明。  
[公众号教程](https://mp.weixin.qq.com/s/6jI7xEbx0OLjM6ho92h01g) · [论文原图](https://www.nature.com/articles/s41586-026-11075-5/figures/1) · [期刊绘图表](https://static-content.springer.com/esm/art%3A10.1038%2Fs41586-026-11075-5/MediaObjects/41586_2026_11075_MOESM6_ESM.xlsx) · [作者目标段代码](https://github.com/ZachPenn/2026_Nature/blob/256d17237e6d2786eac1a947c4828cb654c315d7/17/FosCounts/SEFL17_HClust_Analysis%20copy.Rmd#L664-L769) · [原刊许可](https://creativecommons.org/licenses/by/4.0/)

## 可复用流程

1. 用同一个稳定的 `region` 键关联三张表。 `correlation.csv` 的行与列使用同一套有序 ID。逐项核对矩阵对称、有限、单位对角和相关系数范围。聚类用带符号的 `1 − R` 和平均连接。换数据时应根据研究问题给出截断高度。
2. 将树切割得到的分区与输入的 `membership.csv` 一对一比对。使用该表的簇名对图，允许自动编号不同。只有已核对的分区才能用输入中的组名做图。
3. 以树叶顺序创建相邻的等宽叶位。每个成员的中心为 `rank − 0.5`。同一簇的连续叶位合并为一个半开区间，环的扇区跨度由成员数决定。分支颜色、色带边界、文本引线和强调弧由同一叶序推导。单成员的簇也占一个完整叶宽。
4. 用 `labels.csv` 选择外圈展示名，并指定至多一个 `focus=TRUE` 的区域。引线从真实叶位出发，文本在外侧避让，焦点区间由所选项的簇反查。样式上给强调色更高对比，非焦点组的色阶用于区分相邻区间。
5. 做替代输入时重查同一矩阵双轴、成员、色带跨度和焦点弧位置。精确并列或近并列的合并高度可能因浮点运算出现微小倒序。脚本仅在容差内作单调化，实质倒序报错。结构关系表示轮廓相似性。

## 跑法

依赖 Python 3.11+、R、`circlize`、`dendextend`、`ragg`、Arial。迁移测试另用 `jsonlite`。

```sh
Rscript --vanilla draw_figure.R data results
Rscript --vanilla scripts/benchmark.R /tmp/cluster-annulus-benchmark
```

重新提取时，将期刊的工作簿保存为 `Fig1-source.xlsx`，从空目录读取源表。输出 `correlation.csv`、`membership.csv` 和提取审计，再把案例包的 `labels.csv` 复制进准备好的输入目录。

```sh
python3 extract_fig1f.py Fig1-source.xlsx plot-input
cp data/labels.csv plot-input/
Rscript --vanilla draw_figure.R plot-input results
```

可用第三个命令行参数指定切割高度。 `labels.csv` 只有表头时省略标注。PNG 和单页矢量 PDF 随同扇区跨度和叶序表导出。运行 `scripts/benchmark.R` 可获得独立构造的 15 和 83 项输入，并覆盖乱序 ID、非等组、单成员簇、长标签、可选强调和 8 种错误输入。模拟输入只做迁移与压力测试。跨平台视觉与盲测待独立评估。
