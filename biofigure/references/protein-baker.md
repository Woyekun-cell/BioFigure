# Baker 风格的结构图

新图先用 `--preset baker`。先定读者第一眼要看哪两个对象，再决定哪些链退灰、哪几根侧链画棒、哪里值得放大。已点名样例时只读该样例和[对应命令](../examples/protein-structure/baker-recipes.json)，用本次数据核对链、组分和残基编号。旧 A/B 风格见[主入口](protein-structure.md)。

## 先按画面任务选

| 场景 | 直接看图 | 实际做法 |
|---|---|---|
| 一个互作或一个小分子 | [J1 灰底突出两侧](../examples/protein-structure/Baker-J1.png) | 拉开两个标记在纸面的投影。蛋白灰，组分粉，选中残基青绿。全图找位置，细节里才标名称 |
| 要同时读懂折叠和局部 | [J2 渐变底与深蓝重点](../examples/protein-structure/Baker-J2.png) | 全景保留桃粉至蓝渐变。局部降低带状结构对比，避免暖色组分融进背景 |
| 分组对接结果、链或亚基对照 | [K1–K3 同视角](../examples/protein-structure/Baker-K.png) | 共同参照固定颜色、相机、尺寸与裁切。灰色保留上下文，青绿和粉色始终指向各自对象 |
| 全貌、离子、外形、蛋白与 DNA | [C–F 参数比较](protein-layers.md) | 先看问题需要空间位置还是外形，再换表示方式 |

## 对接图与多组比较

已有坐标先核对模型来源、对应链、参照坐标系。给定的对接姿势、实验结构和预测模型在图注分清。`--view` 只复制相机。若坐标系不同，先核对已有的叠合结果，分开展示不宜直接比较的姿势。不要用不同旋转、不同放大倍率制造组间差异。

- 多组首选同一排并列。固定受体为灰或青绿，只改变有意义的对象。两种已有姿势投影拥挤时拆开，别靠不断加透明度。若比较的是同类位置，每个面板保持同一角色色，组别写在面板外。
- 第一组用 `--rotate` 选角度，下一组用 `--view 第一组/scene.json`，再次明确本组的链色与关注对象。两边均加 `--zoom` 会同时锁住局部视野。主体贴边或重点超框时改共同取景后整组重出。
- K 是同一份[人血红蛋白 4HHB](https://www.rcsb.org/structure/4HHB)的分组着色练习。A/C 为 α，B/D 为 β。三幅使用同一坐标，没有对接评分或组间效应。K1 突出 α，K2 保留两组色，K3 突出 β。仅示蛋白。

```sh
biofigure structure 4hhb.cif --out K1 --rotate 90 0 0 --size-mm 76 76 --dpi 445 \
  --chain-color 'A=#50B9AF' --chain-color 'C=#50B9AF' --chain-color 'B=#D0D0D0' --chain-color 'D=#D0D0D0'
biofigure structure 4hhb.cif --out K2 --view K1/scene.json \
  --chain-color 'A=#50B9AF' --chain-color 'C=#50B9AF' --chain-color 'B=#F4A3AF' --chain-color 'D=#F4A3AF'
```

## 单个重点与放大

1. 有明确位点才加 `--focus 链:残基号`。多个同名组分用 `--component-at 链:残基号` 区分。先看全景，轻转到目标彼此分开且未被前景遮挡。图上相邻不能证明互作。没有证据不补氢键、接触虚线、距离或功能结论。
2. `--zoom` 按标记的原子投影取景，保留原角度和周围结构，重新渲染细节。`--representation component` 单独显示组分，适合球棍说明。它会去掉周围结构，不能替代互作放大。
3. 有遮挡先换视角，再调 `--fade` 和 `--detail-fade`。灰底可从 0.20 和 0.43 起，彩色背景可试 0.18 和 0.54。数值越高，主链越淡。关注残基棒半径 0.19，组分棒 0.30。保留氧红、氮蓝、硫黄及组分铁棕。改碳色用 `--focus-color` 和 `--accent`。
4. `structure-callout` 把全景框和局部画幅对应，两条细线连接。Arial 7 pt 放在框外。按外露端选择 top、bottom、right。只标支撑阅读的对象。检查线端是否指对、标签是否压图，必要时调方向或去掉重复标签。

```sh
biofigure structure 1MBO.cif --out J1 --size-mm 76 76 --dpi 445 \
  --component HEM --focus A:64 --focus A:93 --zoom --rotate 16 32 27
biofigure structure-callout J1/scene.json --out J1/plate --dpi 430 \
  --label A:93 top --label A:64 bottom --label component right --component-name Heme

biofigure structure 1EMA.cif --out J2 --size-mm 76 76 --dpi 445 \
  --component CRO --focus A:96 --focus A:222 --zoom --rotate -98 -40 34 \
  --colors gradient --accent '#415589' --fade .18 --detail-fade .54
biofigure structure-callout J2/scene.json --out J2/plate --dpi 430 \
  --label A:96 top --label A:222 bottom --label component right --component-name Chromophore
```

J1 用[肌红蛋白 1MBO](https://www.rcsb.org/structure/1MBO)的 HEM、His64 和 His93，未显示 OXY。J2 用[绿色荧光蛋白 1EMA](https://www.rcsb.org/structure/1EMA)的 CRO、Arg96 和 Glu222。名称取自坐标，示范标注。两例只为显示选点，不做互作判定。不同坐标要重选视角与标签，勿移植示例编号。

[放大拼版脚本](../scripts/structure_callout.py)用 ReportLab、pypdf 与 pdftoppm，Arial 路径可传 `--font`。输出 183 mm 宽的 PDF 和 PNG。PDF 标签、细框、引线为独立文字或矢量，分子渲染为无损栅格。每次重出核对 `scene.json` 的选区、隐藏项、视角、放大倍率与输入散列，实看最终尺寸。

## 风格依据

遵循 [Baker/IPD 公开规范](https://github.com/baker-laboratory/baker-lab-figure/blob/ee5aaa47060ed116d7ae2d2429761ae6ab07f9e0/static/core/ipd-baker-profile.md#protein-structure-panels)的视角、突出重点、颜色一致和终尺寸检查。实看 Watson 等 Nature 论文的 [Fig. 2a](https://www.nature.com/articles/s41586-023-06415-8/figures/2) 灰参照与暖冷渐变、[Fig. 3d](https://www.nature.com/articles/s41586-023-06415-8/figures/3) 双框放大、[Fig. 4c、f](https://www.nature.com/articles/s41586-023-06415-8/figures/4) 同色参照与棒状重点。

保留[公开渲染代码](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/rf_diffusion/dev/paper_vis.py#L51-L77)的无投影、抗锯齿 2、描边模式 1、增益 0.1，结合[七色渐变](https://github.com/RosettaCommons/RFdiffusion2/blob/d365cbf4db3958814a9f8e4f6f94fa309dfebc2b/pymol_config/mass_good_rainbow.py#L10-L18)。BioFigure 试画后把边线调为 gray42，环境光 0.53，直接光 0.45，反射 0.45。局部取景、透明度、配色与标签是本地适配，未取得实验室私有参数。
