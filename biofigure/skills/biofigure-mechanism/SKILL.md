---
name: biofigure-mechanism
description: BioFigure 子流程。按研究证据从文字、图注或参考图画科研机制图、图形摘要与生物示意图。调用宿主 ImageGen 试画，或联用 Scientific Illustrator 与 cell_su7 重建可编辑源文件。Use for evidence-bounded mechanism illustrations, not quantitative plots or atomically accurate structures.
---

# BioFigure 机制图

用户只需描述科学问题和希望交付的版本。由宿主读材料、填场景、调用工具、实看、改错、交付。下列命令均由你执行。只咨询、审阅或要提示词时停在相应步骤，不自动生图。当前明确要求优先于模型与默认项。

**新画默认用 ImageGen 生成接近 BioRender 的二维科研插图。** 先设计一个有辨识度的视觉中心，让主图、辅助图和文字有疏密与大小变化。用有机轮廓、结构遮挡、精细的内部线条和柔和局部明暗建立层次。浅色组织、白底、同色细轮廓，重点信号用少数强调色。避免珠光、强反射、光晕、立体投影和机械地均分画布。成对比较保持同尺度。用户指定其他风格时照办。单纯局部编辑沿用原图画风。只要求生图时全程使用 ImageGen，可编辑稿按需另做。

## 分流与读图

**从论文新画机制图时，优先用文字摘要。** 没有现成图，用户给了摘要或要求摘要生图时，运行 `biofigure agent plan --request "仅根据文字摘要，用 ImageGen 画机制图" --no-search --no-preferences`。确认 abstract_only、blind 为 true，images、references、studies 为空。跳过下文的看图、查库和参考建议。只从摘要提炼机制与视觉对象，分句编号，scene 设 abstract_sentences 和带句子编号的 claims，按[摘要输入](references/method.md#摘要输入)执行。用户另给正文、结果或指定参考时按授权范围处理。普通画图无需查看作者原图。

**盲画对照**按[盲画顺序](references/method.md#盲画顺序)隔离材料。明确只看正文则用过滤后的正文，要求只读摘要时不读正文。保存首稿和逐项回读后才打开指定作者模型，首稿不修饰、不调换。已读过原图或正文的论文不用于新的摘要盲测。普通复现仍按指定参考处理。

- 运行 `biofigure agent plan --request "原话"`。可带 `--family schematic-mechanism`、`--case-id GA-…` 或逐张 `--reference-image 文件`。来源明确时直接打开指定图，按要求只借构图、配色或修改指定区，不重新选图。仅要相似画法时不得带入案例结论。指定可编辑图卡先取匹配的源文件。
- 传入的原图、SVG 或 PPTX 与库中记录逐字节相符时，`exact_id` 给出编号。重导出位图的 `tentative_match` 只供找回源稿。再按该 ID 查卡，实看双方地标、文字和连线。保留用户改动，禁止自动替换。明确不查库用 `--no-search`，也跳过下条荐图。
- 没指定图按[父流程](../../references/workflow.md#参考硬门)查 `biofigure find --cards --offline --query "结构与目的"`，同时查机制图专库。无预览记录原因。对照主推荐与备选，以证据和空间关系决定。专库仅自动列许可字段为 CC BY 的参考图卡，另列论文面板笔记。需改编、转交原图或发布前，另核原出版页、图注、第三方署名与改编条件。
- 新机制概念图、明确指定 ImageGen 复刻或局部编辑用 `imagegen`。只要提示词用 `prompt`。现成图转可编辑、直接要可改版用 `editable`，跳过生图。先生成再转可编辑用 `both`。用户要先看生图再决定是否转可编辑时，先停在 ImageGen 稿。同时有定量或结构面板只为示意区域调用 ImageGen，真实数据走原 [prepare 与 CP](../../references/figure-execution-gates.md)，蛋白坐标走 [structure](../../references/protein-structure.md)。不把 ImageGen 声明成 R 或 Python 渲染器。
- 先用宿主视觉打开原图，读全图和关键局部。记录主体朝向、相对地标、区室边界、遮挡、标签逐字稿、每个线头与末端。检查箭头穿膜与局部放大是否指回正确位置。像素统计仅提示内容分布。无原图时以正文、图注和实验条件为准。难以确定的关键方向不猜，保留未决或只问真正改变结论的缺项。

## 从证据到场景

论文中的“起源于”“其中一部分转变为”“随后促进进展”要分开核。先标出研究对象从哪里来，再说明哪些细胞改变身份、谁接收信号。单写群体缩写不能替代起源关系。首次出现的关键缩写在空间允许时就地展开，否则配简短图注。希望独立读图时，把必要限定直接放入画面。

**先把必要关系写成一句完整的话。** 哪种条件下，谁通过什么作用改变了谁？摘要写“必需”用 `required_for`，仅知调控但不知促进或抑制用 `regulate`，细胞命运转变用 `fate`。三种作用均给线写简短的 `label`，登记进 labels。每条决定结论的有向关系，在对应 claim 的 `links` 中写明起点、作用与终点。某个分子只在列表中出现，不能算其调控已经画出。看[作用与画面核对](references/method.md#作用与画面核对)。位置和颜色已能说明的比较可用 cue，不额外连箭头。

**从论文新画**先读[从问题到图形](references/method.md#从问题到图形)。根据论文主张选出能区分解释的条件、干预或具体结果。在 scene 的 `claims` 里把每个必要结论绑定到画面实体。记录一项即使图很漂亮也会改变结论的误读。优先解决条件、符号和生物学地标，压缩重复字标与装饰。修饰用 `modify`，靶点沉积用 `deposit`，两者均写 `mark`。转运用 `transport` 并写 `via`，时间用 `order`。纯局部改图沿用原有范围。

1. 用一句话说清读者应看出的差异。按物种、组织、条件、时间、测量对象分开记。对每条边先找原句或结果位置，区分本研究、引用、模型与假说。共表达、富集、对接、配体受体预测和时序先后都不能独立证明调控。仅定位不同不画运输。相互作用也不自动给出方向。
2. 参照[实测试画的合成场景](references/example.json)在项目 work 写 scene.json。按[逐句解读](references/method.md#逐句解读)核对否定词、比较基线和未测条件。用 focus 写第一眼要看到的差异，composition 写视角、比例与阅读路径。按[二维示意与层次](references/method.md#二维示意与层次)选画法。默认省略 style 或填 `BioRender`，不另加 lighting。其他画风按需填具体 style 和 lighting。仅使用获准传给生图工具的视觉描述。布局选 [8 种构图](references/compositions.json)中的主类型。记录实体形态、位置和来源。相同分子跨区室、跨条件用不同实例 ID，保留同一视觉身份。不要擅自给化名加上酶、受体等分子类别。
3. `biofigure mechanism build scene.json --output work/机制图/任务名/v01` 在新目录写证据、对象、哈希与适用的提示词。保留同一 task，修改另建 v02。核对本轮 prompt.txt，特别看证据、具体标签、引线和禁添项。原始文稿、敏感材料、路径、引用和隐私留本机，仅经授权的最少绘图内容可交宿主。场景校验不验证文献真伪，不授权正式成图。

## 实际调用与回读

**动态过程与多分子共同作用**　生图前读[时间、条件与接触](references/method.md#时间条件与接触)。先定比较轴。按时间发生的状态在 claim 里写 `sequence`，共同完成一项作用的参与者写 `together`，必须看见边界接触的两方写 `contact`。均引用本项 anchors 中的实例 ID。用 cue 指明具体的差异、分工或接触位置。不要把条件对照接成时间轴，或把区间终点再画成下一阶段。同尺度对齐地标，局部放大另标位置。首稿核验时分别转录这三种信息，不能从提示词照填。

**精确数字旁的装饰**　标注 nt 或 bp 长度时优先画连续线。需要数出碱基时为各实例另设 count、unit。inspect 若留出 lengths，填实见整数，无可数单元且确为连续线才写 continuous。数不清就保留 null 并说明。检查标签、刻度和画出的数量是否一致。

**复杂分子调控**　先画出一个能区分机制的局部。处理多底物、同一靶点受到相反调控、修饰接力或位点替换时，按[复杂分子调控](references/method.md#复杂分子调控)分清每一态的条件、受体、标记和作用。用独立 ID 表示同一分子的不同状态。优先用形状与局部色彩维持身份，给接力中间体和每个线端留出净空。删去重复的路径指令。把条件直接写在分支上。

**标记也要看归属**　用 `mark` 指明 modify、deposit 的产物标记，已知位点可写 `P@S14`。静态或多标记状态可在实体中填 `marks`。inspect 给出空白回读项，按图逐个填见到的标记和位点。全局出现过某个符号不能代替它在指定位置出现。检查同一结局是否被两道弧重复指向，普通引线、先后提示和因果箭头分开看。

逐条看清文字附在哪条线上。带作用词的连接在 `connectors` 对应项加实际 `label`。受体、膜内外或亚基的位置会影响结论时，给有向关系加 `start_at` 或 `end_at`，实看连线两端后在 connectors 按实际位置登记同名字段。漏词、线端错位或放错线时按实记录，工具会把与缺边冲突的 clear 标为 unchecked。单独检查标题是否抢占主画面、作用线是否穿过细胞器、同组不同对象能否找到各自的条件和结局。

对影响物种辨认、复合物组成或比较的固定数量，给每个相关实体分别设正整数 count 和可见部件名 unit。inspect 留空 counts，必须回看每一处再独立填写整数，不清楚则留空并返修。禁止给未知化学计量或示意性细胞密度指定生物学数量。

有 claims 的任务，inspect 会留出逐项空表。先按成图写每项可见证据 seen，verdict 填 clear、partial、wrong 或 missing。应能从画面辨认必要条件和结果。只在提示词中出现的内容不能判为清楚。review 和 status 统计各项，缺项、空记录或非 clear 须复核。这里是人工观察的核对，不是自动识图打分。

- **ImageGen**　用宿主的 `image_gen`（Codex 工具 `image_gen__imagegen`）把核过的 prompt.txt 作为 prompt 真正生成。新图不附参考参数。仅编辑明确指定或许可的图，先看本地原图，再用 `referenced_image_paths` 和“只改哪些，保留哪些”的局部指令。透明背景按要求。若宿主没有该工具，保留交接包并明确尚未生图。禁止自行换付费 API。保留原始导出，将本轮候选保存为 RUN/figure.png。
- **审图**　运行 `biofigure mechanism inspect RUN`，绑定实际图和清单哈希，登记未评价的本机配色候选。按[两遍看图](references/method.md#两遍看图)回读到 RUN/observations.json。在 readback.meaning 和 readback.appearance 中分别写亲眼看到的 seen 和判断 ok。labels 填实际出现的不同字符串，locations 按实例填位置及身份是否正确，connectors 按[端点表](references/method.md#回读表)转录所有可见关系。checks 逐项按实填布尔值，issues 写问题列表，确无问题才填空列表。执行 `biofigure mechanism review RUN`。通过只说明与回读相符，不能代替看图和专业判断。
- **返修**　图好看但有局部错误时以原始生成图为输入，用 ImageGen 限定修改部位，写明保留的结构、轮廓、颜色和标签。换画风时先清掉旧稿在画布、构图、实体和光照中的冲突描述，保留科学约束。位置反复失准时改变取景或显露关键地标。修后重查整张图。优先交付图意和画面两项均通过的版本。仍有问题时说明缺口，不把不合格的候选当成定稿。
- **可编辑**　直接可编辑时用 Scientific Illustrator 的 design-scientific-figure。有原图或 both 以核过的图和证据表调用 recreate-scientific-figure。按[可编辑对象重建](../../references/schematic-mechanism.md#可编辑对象重建)在绘制前明确完整拖动单位和部件。文字、箭头和边界独立，SVG/PPTX 用相同 ID。运行 `biofigure check-objects --objects RUN/objects.json --svg RUN/figure.svg --pptx RUN/figure.pptx --slide 1`，仅 SVG 时省略 PPT 参数。用本机 cell_su7 校验器，不自动调用远程识别。draw.io 保留原生源并查对象和连接。用 audit-scientific-figure 与 correct-scientific-figure 复核修正，另记目标软件试移、改色、保存重开。未经许可不抢前台。
- **管理与交付**　用 `biofigure mechanism status work/机制图/任务名 --check-objects` 回查各版、源文件、必需标签与对象。按[父 Skill](../../SKILL.md)逐关核验正式稿，未完成仅作候选。图注说明生成区域、线型、假说和证据来源。按投稿目标查当时期刊政策。认可、收藏、发布分别处理。
