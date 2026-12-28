# 结构图层的取舍

[实画 C1–F4](../examples/protein-structure/Baker-Layers.png) · [每张的参数](../examples/protein-structure/baker-recipes.json) · [主线放大与对照](protein-baker.md)

按编号只取所需记录。第一项是示例坐标编号，第二项是传给 `biofigure structure` 的参数。共用 `--preset baker --size-mm 76 76 --dpi 445`。换入本次坐标时重核链和组分。角度是样例专用。不同视角各自取景，不据此比较大小。

| 参考 | 先选 | 什么时候换 |
|---|---|---|
| C · [1EMA](https://www.rcsb.org/structure/1EMA) | C1 看折叠，C2 在同方向把背景改灰，青绿突出 CRO | 看不清桶内就沿轴转到 C3。C4 单独显示发色团，用 `--representation component --component-style balls`。要保留周围残基用 J2 |
| D · [1MBO](https://www.rcsb.org/structure/1MBO) | D1 色带看主链，D2 用 `--representation cylinders` 简化螺旋 | D3 的 `shell` 交代外形，D4 只看血红素球棍。需要看相对位置用 J1。四例都不显示 OXY |
| E · [1CLL](https://www.rcsb.org/structure/1CLL) | E1 侧视让四颗球分开，E2 简化主链，E3 用薄壳同时保留外形 | E4 端视强调空间层次。选择离子用 `--component CA`，仅匹配非聚合、非溶剂的残基名 CA，勿按原子名 CA 选择 |
| F · [1KX5](https://www.rcsb.org/structure/1KX5) | 小图先看 F1 主干。F2 看组蛋白表面与 DNA 相对位置。F3/F4 看正侧面 | `--nucleic backbone / ladder / bases` 逐步增加细节。小尺寸碱基挤成一片时退回主干。I、J 深浅蓝。A/E、B/F、C/G、D/H 分别表示 H3、H4、H2A、H2B，各对同色 |

### 试画时暴露的问题

- 在 E 的视角，实心 `surface` 把四颗球几乎全遮住。换薄壳后可读。表面颜色只表示链，灰壳无密度或电势含义。
- D 同时设透明表面与透明卡通时，螺旋几乎消失。`shell` 只让灰壳透明 0.83。螺旋太粗时退回普通卡通。默认圆柱半径 1.85。
- 无内部键的组分用球，避免棒状图为空。多于一个同名组分时全景可以一起显示，局部用 `--component-at` 指定一处。棒图还原已有显示连接，不推断键级。
- 细轮廓沿用 Baker。只有特别指定其他质感才用 `--lighting soft` 或 `--lighting relief` 比较无边柔光和表面明暗，这两种会覆盖预设光照。多链核酸超过两条时共享深蓝，不能用它来判断链身份。

球棍比例参考 [PyMOL 官方预设](https://github.com/schrodinger/pymol-open-source/blob/5c448d743291f79599b9570cd7dbd7d1f9c12bec/modules/pymol/preset.py#L144-L164)，棒半径 0.14、球缩放 0.25。灰壳和圆柱参考[公开脚本](https://github.com/pagel-s/pymol-viz/blob/4273c184fc489d5a81e798ff1cd908de0c20c0b0/pymol_vizsuite.py#L525-L539)，核酸参考 [MooersLab](https://github.com/MooersLab/EasyPyMOL/blob/098426f55712bf4eb737c9da75f8f6f032ccbf69/startupAliases.py#L207-L237) 与 [PyMOL Wiki](https://wiki.pymol.org/index.php/Overview_of_nucleic_acid_cartoons)。表示方法来自这些公开示例，配色与轮廓按 Baker 图风格适配。
