# 蛋白质结构美化 · PyMOL

本地单状态 PDB、CIF 或 mmCIF 用 `biofigure structure`。新图默认 `--preset baker`，沿用场景时优先原预设。先读[分组对接图、单个互作与局部放大](protein-baker.md)对应一节。点名截图马卡龙仍用 `macaron`。指定结构与风格直接用。只有图片可学风格，恢复几何需要坐标。渲染需要 pymol2、Pillow、pypdf、PyYAML 和 NumPy。结构域轨道、丰度图按原流程走。

```sh
biofigure structure model.pdb --out work/overview
biofigure structure model.pdb --out work/looks --preset compare
biofigure structure model.pdb --out work/soft --view work/looks/scene.json --preset lab --palette macaron
biofigure structure complex.cif --out work/chains --colors chain --palette biofigure-macaron-8
```

## 选样式

优先看[局部 J1/J2 和分组 K](protein-baker.md)。另有[单链 A1–A6](../examples/protein-structure/1qys-fold.png)和[多链 B1–B6](../examples/protein-structure/4hhb-chains.png)。只打开相关一张。点名后直接用[配套代码](../scripts/structure_render.py)换入本次坐标。仅在想比较旧风格时用 `compare` 同视角输出 macaron、paper、lab。

| 编号 | `--preset` | `--palette` 或映射 | 实看后适用范围 |
|---|---|---|---|
| A1 | macaron | macaron | 截图同款。七色平涂、细边，折叠概览的起点 |
| A2 | paper | paper | 淡粉蓝、黑边，远端浅，缩小时注意细环 |
| A3 | lab | lab | 桃粉至靛蓝、灰边，前后层次更强 |
| A4 | lab | macaron | 保留截图配色，增加曲面明暗 |
| A5 | macaron | biofigure-aqua-blue | 青蓝连续渐变，便于与其他面板配色协调 |
| A6 | macaron | lab | 深蓝末端与平涂边界在小图里更分明 |
| B1–B3 | macaron、paper、lab | biofigure-macaron-8 | 同一套四色看四条链。B1 轮廓清晰，B3 螺旋立体 |
| B4 | macaron | 青绿 #70B9BB、珊瑚 #F4A17D | 两类亚基，缩小后仍容易区分 |
| B5 | lab | 雾蓝 #769ACA、金 #EFB562 | 两类亚基，强调曲面 |
| B6 | macaron | biofigure-contrast-8 | 四色区分相邻链，适合轮廓密集图 |

A 组为 [Top7 1QYS](https://www.rcsb.org/structure/1QYS)，`--rotate 210 -14 -107 --size-mm 70 88 --dpi 520`。B 组为 [人血红蛋白 4HHB](https://www.rcsb.org/structure/4HHB)，`--rotate 90 0 0 --size-mm 89 77 --dpi 480`。仅示蛋白主链，不显示血红素。B4、B5 按该条目的 α 链 A/C、β 链 B/D 配色，其他结构要重核对应关系。

```sh
biofigure structure 4hhb.cif --out work/subunits --preset macaron --rotate 90 0 0 --size-mm 89 77 --dpi 480 \
  --chain-color 'A=#70B9BB' --chain-color 'C=#70B9BB' --chain-color 'B=#F4A17D' --chain-color 'D=#F4A17D'
```

## 使用与核对

- 单链默认按原子顺序渐变，不代表置信度、保守性或电荷。多链按链 ID 着色，优先复用作者或正文映射。两至三链可用 IPD 色。自定义时列足各链，同类可同色。内置[色板](palette-system.md)按连续或分类选择。
- 初始正交视角按可见轮廓取景。先看遮挡，按需用 `--rotate X Y Z` 转相机。比较时用 `--view` 复用同一坐标系的相机或传入 PyMOL 的 18 个数的 JSON 数组。相机复用不会叠合结构。换文件核对二级结构，转换格式可能丢失注释。
- 新目录留 PNG、无损栅格 PDF、PML 和 scene.json。PML 各用一个新 PyMOL 进程，载入同一坐标后重放。同进程连续换场可能改变边缘像素。保留原坐标，核对输入哈希、链色、隐藏对象、版本、远端结构与裁切。图注在图外说明来源和色义。自动检查不能替代实看。
- 组图将面板作为输入，按[正式流程](figure-execution-gates.md)走 CP1–CP4。文字另加，沿用 Arial 与字号比例。[同规格拼版](../skills/biofigure-layout/references/assemble.md)实测对齐，终尺寸复查。

## 依据

[Baker/IPD 公开规则](https://github.com/baker-laboratory/baker-lab-figure/blob/ee5aaa47060ed116d7ae2d2429761ae6ab07f9e0/static/core/ipd-baker-profile.md#protein-structure-panels)用于视角、颜色和终尺寸审阅。[公开范围](https://github.com/baker-laboratory/baker-lab-figure/blob/ee5aaa47060ed116d7ae2d2429761ae6ab07f9e0/references/ipd-baker-figure-requirements.md#protein-structure-panels)未含私有渲染笔记。保留 BioFigure 原有 R 优先策略。

- macaron 源自用户提供的两张「一只迷途书虫」PyMOL 教程截图。保留七组 RGB、环境光 1、直接光和反射 0、轮廓增益 0.005 及带宽。白底、按蛋白选择、定尺寸取景为本地实现。
- paper 取自[论文绘图参数](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/rf_diffusion/dev/paper_vis.py#L51-L77)和[提亮渐变](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/rf_diffusion/dev/paper_vis.py#L241-L258)。lab 取自[通用光照](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/pymol_config/colors.py#L23-L45)和[七色图谱](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/pymol_config/mass_good_rainbow.py#L10-L18)。搭配及取景是 BioFigure 的适配。
