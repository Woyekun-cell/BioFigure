# BioFigure 配色库

基础色板保存在 `palettes/palette-library.yaml`，连续色阶见 `palettes/scientific-scales.json`。先按数据语义选 `categorical`、`sequential` 或 `diverging`，再按类别数、背景、标记大小和跨面板一致性选择具体色板。用户颜色优先。

来源分三层：Okabe–Ito、Paul Tol、viridis、Scientific Colour Maps 等强调可访问性；ggsci 的 NPG/AAAS/Lancet/NEJM/JAMA 仅为期刊图形启发，不是期刊官方色标；Morandi、Macaron、Navy–Coral、Marine Stress 是 BioFigure 自定义方案，不宣称天然色盲安全。

## 按口语选色

用户可以用风格、使用场景、色板编号、中文名称、标签或 HEX 选色。Agent 在项目任务目录内保存决策，复选时提供上轮文件。直接回复风格和对应图元，只有看过实际表格后才使用真实组名。每次对比保持图元与数据相同。无标签时用 A–E 五类模拟，不能把这五个标签复用到新数据。

```sh
biofigure agent colors --list
biofigure agent colors --request "多组对照用 B03 灰蓝·灰粉·青绿" --output first.json --preview first.png
biofigure agent colors --previous first.json --request "换一批" --output next.json --preview next.png
biofigure agent colors --previous next.json --request "就用第二套" --output picked.json
biofigure agent colors --request "对比 B06、B08、B12" --levels A B C D E --mark stack --preview trio.png
```

## 按研究问题给整图配色

分类色板用 B 编号，名称按顺序列出前三色。回复先给用途和实际标签对应的 HEX。旧名只作检索别名。渐变用 G 编号，按数值从低到高读。分类图例保留独立色块，连续变量单独给带刻度的色条。同一变量跨面板比较时统一变换、范围、方向和缺测标记。不同统计口径要分开标单位。

| 研究问题 | 配色与图例 |
|---|---|
| 对照和处理怎么分组 | B06 深蓝·橙红·青绿。两组用前两色，标签固定后跨图沿用 |
| 三类堆叠和注释条 | B05 紫·浅橙·浅蓝。整柱外缘和图例色键分别描边 |
| 只有一个重点组 | B18 红·深灰·浅灰。确保重点类别对应红色 |
| 表达量、丰度 | G01 浅绿到深青。区分零与缺测 |
| 拷贝数、非负计数矩阵 | G02 浅灰经青蓝到深紫。若用对数变换，按原始计数标刻度 |
| 分别统计扩张和收缩 | G03 浅绿到深绿、G04 浅蓝到深蓝。两侧从零向外加深，保持相同单位和上限 |
| 行标准分数或带方向的变化 | G05 蓝经浅灰到红。核实零点和比较方向 |
| 相对祖先的拷贝净变化 | G06 蓝经浅灰到绿。负值收缩，正值扩张 |
| 富集强度、信号强度 | G07 浅黄经橙到深红（YlOrRd）。注明所用统计量，避免混淆富集倍数与显著性 |
| 表达量、细胞密度 | G08 浅粉经玫红到深紫（RdPu）。浅色点保留深描边 |
| 拟时序、连续评分 | G09 紫经青绿到黄（viridis）。低值暗、高值亮，标明起点 |
| 荧光强度、空间信号 | G10 黑经紫红到浅黄（magma）。高值最亮，跨样本比较时统一范围 |
| 带方向的差异、相关系数 | G11 橙棕经浅灰到紫（PuOr）。以零为中心时负值橙棕，正值紫 |
| 相对基线的偏差 | G12 棕经浅灰到青绿（BrBG）。以实际参照值分开两侧 |

G07、G08、G11、G12 取自 RColorBrewer 1.1-3，G09、G10 取自 Matplotlib 3.11.2 完整 256 色表。[色表来源与署名](../palettes/THIRD_PARTY_NOTICES.txt)。

```sh
biofigure agent colors --request "表达量、拷贝数和家族扩缩怎么统一"
biofigure agent colors --request "G02" --limits 0 81 --preview copies.png
biofigure agent colors --request "行标准化热图 G05" --limits -3 3 --center 0 --preview z.png
biofigure agent colors --request "比较 G07、viridis、magma" --limits 0 1 --preview compare.png --output compare.json
biofigure agent colors --request "选第二套" --previous compare.json
biofigure agent colors --request "相关系数 PuOr" --limits -1 1 --center 0
```

没有范围时先提供选色依据。发散色阶必须指定有依据的中心，不能从最小值和最大值猜测。样册的 0–1 和 −1–1 为模拟值。单一渐变与分类配色分开记录。组图试画通过 `proof.json` 的 `gradients` 核对各层用色。四联图允许通过 `--colors "B05 G01 G05"` 分别指定堆叠、气泡和带方向的数值。八联图默认复用参考所用的 G01–G04。可用 --colors "拷贝数用 G08，表达量用 G10" 改两层，扩张和收缩保留 G03 与 G04。R 可按 G 编号调用 `bf_palette("G01", n=256)`。

样册 B01–B20 各六色，默认按标签顺序取前 N 色。R 可用 `bf_palette("bf-b06", levels=...)`。标签锁、避色或项目约束改变了实际配色时按决策文件复用。自动推荐还会核对背景、透明度、类别数、实际色差、项目约定和同图族显式偏好。超过六类另选更长色板或分面。连续量和有科学中心的色标沿用原有独立流程。深色方案需在实际背景检查，黑白打印另核亮度，未对成图做色觉安全认证。

`scripts/style_intent.py` 负责口语排序，`scripts/palette_book.py --output-dir 新目录` 可重新生成选样册。生成的方案只记为候选。试画的实际标签及色值、喜欢、要求修改和否决分别记录。明确选中本图用色也不自动设为日后默认。

## 按要求筛选和复用

用户直接描述目标，Agent 负责把数据含义与审美要求分开。固定颜色、排除条件、项目样式和图例应逐项与原话比对。未识别的描述不推定已经满足。跨面板先取完整类别并集，批次内共享同一份回执，读取时允许重排或取子集。首次按传入标签顺序分色。用同一份表，不依据每个面板的新行序重新分色。

```sh
biofigure palette --kind categorical --family composition --levels A B C D E --color-by taxon --mark stack --request "柔和多色相，堆叠柱只描外缘" --preview compare.png --output palette.json
biofigure palette --levels E A C --color-by taxon --project-style palette.json
biofigure palette --levels Control Treatment --mark point --request "Control用藏蓝，Treatment用珊瑚橙" --alpha 0.85
biofigure palette --kind diverging --limits -2 7 --center 0 --mark heatmap --request "上调蓝，下调红，检查色觉" --output effect.json
```

1. 先区分分类、顺序、发散，后两者写实际范围，发散必须明确中心。顺序渐变不跨成发散色。可指定方向和高低端颜色。无合适的色板就说明冲突。别拿调色命令决定统计方向、截断、缺测或阈值。
2. 当前明确指定的 HEX、标签色相、命名方案及禁用色优先。锁单色可重复传 `--lock 'Control=#336699'`。项目样式的 `palette.semantic_colors` 可直接按标签写 HEX，也可先按变量再按标签，嵌套时传 `--color-by`。离场标签保留原色。覆盖项目锁须在项目样式登记并重新验图。历史偏好只能影响同图族的未锁部分。色板名字冲突或色数不够要先说明，禁止循环补色。
3. 分类色从每套容量足够的候选中枚举子集。用背景和透明度合成后的 OKLab 最小色差、色调偏差、彩色色相数及背景明暗对比评分。点线的对比惩罚比大面积填色严格。未限定样式时适度偏向库默认。只在显式点名时加载 cpnet 原序五色。
4. 对入围的三套分类映射模拟色觉。明确要求色盲友好时，先对候选颜色统一模拟，把每个子集在三种重度模拟中的最小色差加入评分，再比较各套的最优子集。CAM02-UCS 距离低于 10 仅作筛查，检查对应标签的形状、线型、位置或直接标注。连续色请求色觉检查时抽查 17 个位置。小色片诊断不能代替最终尺寸复核。
5. `--preview` 给出最多三套候选的同数据模拟预览，便于比较。JSON 含 `mapping`、`selection_basis`、`filters`、`preferences_used`、`warnings` 和 `alternatives`。分数只在当次条件下排序。堆叠柱默认只描外缘、分段相接，每个图例色键另描细边。上次临时取消描边不能作为本次默认。预览中 S1 至 S5 为示例，不能用作研究数据。选定备选后锁其完整标签字典。
6. 可将同一组参数填入 request.yaml 的 `palette_request`。`biofigure prepare` 通过预检后写出 `palette_decision`，绑定选择器、诊断程序与色板库哈希。写入项目样式后按正常 Design Spec 和渲染授权继续。R 先加载 `figure_style.R`，从 `bf_read_palette("preparation.json", levels = levels(df$group))` 得到具名颜色，传给 `scale_fill_manual(values = cols)`。连续量用 `bf_read_palette("effect.json")` 得到原生映射函数。Python 分类图读 `decision["mapping"][label]`；渐变的 `stops` 已含方向，按 `limits` 和 `center` 对齐，短色板需插值。透明度、背景和描边由图层显式落实。

```yaml
palette_request:
  kind: categorical
  levels: [Control, Treatment]
  color_by: condition
  mark: point
  request: "低饱和多色相，避开紫色"
  locked: {Control: "#245383"}
```

## 基础绘图函数默认与完整渐变

直接调用基础绘图函数时默认使用较深的颜色。无序类别（≤8组）用 `biofigure-contrast-8`，顺序量用 `biofigure-aqua-blue`，有明确参考中心的正负量用 `biofigure-blue-coral`。载入已锁定的项目样式或复现指定原图时，优先使用已声明的颜色。旧明亮方案仍可通过 `biofigure-bright-8`、`biofigure-light-aqua-blue`、`biofigure-light-blue-coral` 显式选择。类别超容量时另选或分面。

新默认渐变在 `palettes/contrast-luts.csv`，旧明亮渐变在 `palettes/bright-luts.csv`，原始科学色表在 `palettes/continuous-luts.csv`。新默认基于可复算的 HCL 参数和经过 sRGB 色域检查的完整查找表。顺序色有 256 级，发散色有 257 级并保留准确的中性色。YAML 的九色仅供预览。R 统一入口在 `figure_style.R`：

```r
bf_palette(kind='categorical', levels=c('Control','Treatment'))
bf_scale_fill(kind='sequential', limits=c(0,1))
bf_scale_colour(kind='diverging', limits=c(-1,4), center=0)
bf_colour_function(kind='diverging', limits=c(-1,4), center=0)
```

后者用于ComplexHeatmap等原生色函数。连续尺度必须给limits；发散必须给内部center，不对称范围也保持中心色准确。两后端越界均作NA；截断须在数据处理时声明。缺失色默认`#D9DDE2`。白底稀疏点图需检查浅端消失，可显式`direction=-1`，并同步反向图例；不靠整体降alpha美化连续梯度。

Python 的 `bf_style()` 为未显式设色的分类图层使用同一套默认分类色。连续尺度按数据语义显式设置。正式渲染绑定实际使用的色板库及其查找表，以便锁定本次配色。

[源码学习、诊断与样张](../benchmark/library/color-science/palette-refresh-20261025/learning.md)含亮度、色觉模拟及旧色表比较；数值筛查不替代实际成图验收。

## ColorPalettes.net

24套原始5色已内置，ID为`cpnet-编号-5`，按分类色显式调用；不补色或当连续渐变。编号、用途和CC BY-NC-ND4.0限制见[来源说明](../benchmark/library/color-science/palette-refresh-20261025/variants/colorpalettes-net/learning.md)。

```r
bf_palette('cpnet-4712-5', levels=c('A','B','C','D','E'))
```

分类色不表达大小；顺序色只用于有序或连续量；发散色仅用于存在真实零点、基线或参考中心的变量。禁止因“好看”给无中心数据套发散色，也禁止把类别映射成同色相深浅造成伪顺序。
白色中心只表示声明过的中性值；两端须按相同limits映射，跨可比面板锁定中心和范围。若零附近仍含重要差异，避免过宽白区造成信息消失。

每次调用记录palette ID、语义映射、limits、center、NA色、截断和用户覆盖。`source_claimed_safe`仍须检查实际标记；`diagnostic_required`运行`palette_check.py`或记录R colorspace色觉模拟与色差指标；两者距离阈值不互换。用形状、线型或标签补充分类色。

按最终尺寸检查实际点、线和格子相对背景的可辨性，尤其是透明填色、发散色中点和浅色边缘。缺失值用可识别的色或符号区分于有效零值。越界值若压到色阶端点，注明范围和受影响数量，保留原值。顺序渐变检查实际使用步数下的亮度顺序。类别在色觉模拟或灰度下难区分时，优先用描边、形状、线型、直接标注或分面补足。 [Bizard 配色指南](https://openbiox.github.io/Bizard/zh/Colors.html)

从论文学习配色时，分别标明“源码参数”“原图观察”“内部质控图”；仅看原图不能宣称精确 HEX。类别颜色用标签→色值命名映射，不依赖数组顺序；若两个脚本顺序不一致，先核对实际标签。不同变量、模态或量纲默认各用可区分的配色与独立色标，即使它们都用了 z 分数。同一变量且变换、单位与色义一致时才共用色标。发散色标两端有具体语义时，两端都直接标明，例如 Younger / Older。CP2 在 Spec 记录每栏的色板、范围、中点和端点含义。CP4 在最终尺寸核对每条色标与对应面板，以及两端文字的完整性。随机生成的质控类别色不能冒充发表图配色。

## 项目一致性硬门

项目首图创建唯一 `project-style.yaml`，锁定 palette ID、变量→色值、字体角色字号和允许尺寸等级。每张 Design Spec 用相对路径与 SHA-256 绑定；`validate_design_spec.py` 逐项比对。相同语义跨图必须同色，同一项目不得因图型切换而换色系。确需偏离时写 `exception_basis`，更新注册表哈希并使旧验收失效。

期刊启发色板通过 ggsci 5.2.0 固化为十六进制，避免运行环境变化；连续科学色图记录来源版本。详情见库内 `sources`。

## 用户彩色验收要求

首次渲染即使用语义彩色；参考图黑白时记录用户覆盖，不沿用黑白作为终图。颜色对应类别、模态或连续量，单类别可用单一彩色，不反造类别。轴线和文字可用中性色；只有背景、标题或图例有颜色不算数据图通过。CP4的`semantic_color`检查必须记录`colored_data_marks: true`与实际成图证据，仍须逐图审查可读性；批量交付展示所有终图。
