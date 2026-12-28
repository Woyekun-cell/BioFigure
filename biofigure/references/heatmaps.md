# 热图：可辨方格与密集总览

先声明值：counts、TPM、VST、log强度、行Z-score、log2FC和相关系数不可混用。已处理值不默认再缩放；常量行、NA、截断和色阶中心必须记录。样本ID与metadata严格一一对应。

单图、组合图与小热图均默认[随配色逐格描轻细边](mark-opacity.md#按图型描边)，格子相接，不另加间距。密集总览先减细、调浅并检查导出。

## 矩阵、排序和注释

- 看同一基因在各样本中的相对变化，可对明确输入层做行 Z-score，图例标“行 Z-score”。它以各基因自身的均值和标准差为参照；同色不代表两基因原始表达量相同。看变换后丰度时直接画合适的丰度层；看方向或关联时用明确定义的 log₂FC 或相关系数。常量行或有效值不足时 Z-score 无定义，按已声明规则保留缺失色或记录排除。
- 先验证矩阵的 feature/sample ID 与对应注释键唯一，再按 ID 重排注释表并核对双向缺失。转置时随轴切换注释。展示时间、剂量或处理组时按研究顺序固定列，关闭相应聚类；探索性聚类记录输入层、距离和连接方法。按目标标志物排序时声明方向、并列与缺失处理，确认分片或二次聚类没有重新排序。Bizard 演示了按标志物固定顺序及分块注释。 [Bizard 注释热图](https://openbiox.github.io/Bizard/zh/Correlation/ComplexHeatmap.html)
- 在 ComplexHeatmap 中，注释按矩阵 ID 对齐后交给 `HeatmapAnnotation()`。预定列顺序用 `column_order` 配合 `cluster_columns = FALSE`。若分片也有固定顺序，使用显式因子级别，关闭 `cluster_column_slices` 并核验实际顺序。相同样本的多个矩阵块共享同一列顺序。各块变量、单位、变换或色阶范围不同时使用各自具名图例。
- 颜色表达非负丰度时通常用顺序色；表达相对零值的偏离时用显式以 0 为中心的发散色。记录颜色截断范围和受影响格数，保留实际矩阵值，缺失色与有效零值分开。按最终设备读取实际行列顺序，抽查原始 ID 与格值、分组条、分片和色标的一致性。 [Bizard 颜色指南](https://openbiox.github.io/Bizard/zh/Colors.html)
- 若目标是比较少数基因的准确效应或 CI，优先点线图或森林图。热图用于整体模式时，可另用小矩阵展示需要逐格读值的局部。

## 并排矩阵的共同单位

横向联排前，先说明每行是样本、药物、基因还是汇总单位；行数相等不保证 ID 或生物学层级相同。各块按共同 ID 重排后再拼接，`draw()` 后按每块实际 `row_order()` 还原 ID 和抽查值。ComplexHeatmap 默认由首块控制联排的行序、分片及高度；主表达块不在首位时显式指定 `main_heatmap`。分别设置各块 `cellheight` 不保证导出后仍保持该高度。

二元性状用窄注释，连续表达用声明尺度的矩阵，只有数值说明作用的评分可用中性底色的数值列；缺失保持空白，并在图旁说明缺测规则，不把缺失写成 0。CMap 等分数先核定义、方向和量纲，不能由负分或颜色推断疗效。共用行高时，数据矩阵按实际行列数设主体尺寸；增加画布宽度只能缓解拥挤，不能替代方格测量。不同单位的数值列不与表达量共用色标。

2026-12-07 知识复核：[Bizard 三区块联排](https://github.com/openbiox/Bizard/blob/037300a1364ec145f1c3a0c6831232e4448bdba1/Correlation/ComplexHeatmap.qmd#L543-L599)为合成示例，窄条、主矩阵、评分列层级可借鉴；其长方格、缺值文字及无独立色标的评分填色不照搬。主块控制高度与顺序的行为见 [ComplexHeatmap 官方说明](https://jokergoo.github.io/ComplexHeatmap-reference/book/a-list-of-heatmaps.html#automatic-adjustment-to-the-main-heatmap)。本轮核源图、代码和乱序键反例，未执行该教程或认证渲染器。

## 时序热图与双三角相关矩阵

`biofigure draft` 的时序模板 v2 把完整特征的层次聚类树画在轨迹左侧，矩阵对角线上用方框标出同一棵树切出的簇。缺访或常量特征保留在矩阵中，但不补树枝。用 `--highlight 特征ID` 指定右侧引线标签，可重复；未指定时标每簇内总距离最小的代表，不称为关键基因。实际聚类对象、标签和切簇结果见当次 `tree.json`（有树时）和 `feature-annotations.csv`。树、两块轨迹、相关矩阵两轴均按同一行序读，终尺寸逐面板核对单格宽高。

- 以「时序相关性热图」找同时包含轨迹和关系矩阵的图库案例，如 `cc93616437c3e7145a41`。先展示所选原图。轨迹列为按时间排序的访视，可采用等宽分类格并标实际时间；不要把等宽格解释成等间隔。研究问题若要求读变化速率，另用真实时间轴。
- 若比较两组内的时间轨迹相关，先按实验单位和组 × 访视计算响应汇总，再对相同特征对在两组共同有效的访视上分别计算相关；记录每对用到的访视数、缺测和最低覆盖标准。常量、数据不足和主对角线区分于有效的零。共享相关色标须用于相同统计量；轨迹的标准化值另用色标。相关结构可能来自共同时间趋势，不能说明个体相关、因果或者显著差异。
- 根据研究问题指定或计算一次特征顺序，轨迹行和相关矩阵的两轴全部按 ID 复用。树如果基于完整轨迹，缺测或常量特征留在图上，但不要伪造树枝。用一个预先指定的对象对逐格检查正负号、上下三角、两个轨迹位置与读图一致性。

## 可读离散热图

R/ComplexHeatmap优先。少量数据**每个格子**必须正方形，不是整幅画布正方，也不是数据坐标宽高相等。单格边长由最终尺寸决定：`width = ncol * cell_mm + sum(column_gaps_mm)`，`height = nrow * cell_mm + sum(row_gaps_mm)`；给ComplexHeatmap矩阵主体的`width/height`，不要拿整图`heatmap_width/heatmap_height`充当主体。细白/黑边从0.2–0.4pt试画。每个实际body viewport的格宽高相对误差≤1%，该容差仅处理设备数值误差，不能用于设计长方格。标签、树、分类条和图例另留空间，不计入格子尺寸。放不下先扩容或拆分，不静默拉伸、不删行、不缩字掩盖。

多块不同维度矩阵可加`heatmap_cell_contract.matrices: {matrix_id: {rows: 20, columns: 31}}`，按每个实际`matrix_id`绑定；保留顶层rows/columns兼容单矩阵。每块都须完整覆盖，未知ID、遗漏矩阵、错维度均拒绝；大矩阵不能豁免其他小矩阵的方格或密度要求。

CP2声明`heatmap_cell_contract`：`policy_id: heatmap-cells-v1`、`shape: square`、实际展示的`rows/columns`、`measurement_basis: final_body_viewports_mm`、`max_relative_error: 0.01`。CP3记录每panel/slice的`rows/columns`、`matrix_rows/matrix_columns`、`body_width_mm/body_height_mm`和`cell_width_mm/cell_height_mm`；分片必须完整覆盖展示矩阵，分组gap不能混进格高/格宽。CP4同时记录`final_size_checks.checks.cell_geometry`和`visual_evidence.cell_geometry`的当前图观察；少量非方格、缺量测或缺观察均退回。

ggplot2：`coord_fixed()`是常见构建方法，不是验收凭据。`bf_prepare`与`bf_export_png`分别在真实设备检查tile/raster的全部面板，含数值索引、翻转坐标和facet；热图用`geom_rect`时须由授权contract启用热图审查。导出设备或grob变更后重新量测。窄分类条优先用ComplexHeatmap annotation；手写tile条须在contract的`annotation_layers`声明`{layer: 2, role: categorical-strip}`，运行时要求一维且厚度≤3mm，不能把二维数据矩阵声明为注释来跳过检查。

ComplexHeatmap：在最终设备`draw()`后、关闭设备前调用`bf_complexheatmap_cell_metrics(drawn, 'heatmap_name')`；逐row/column slice量测，使用绘制对象实际order长度，不能用原始输入行数、总画布比例或仅`bf_square_body()`算术结果代替。PNG/PDF各自在原后端重验，不拉伸位图修形。最终凭据必须带`heatmap_cell_policy_id`、`checks.cell_geometry=true`和实际`heatmap_cells`；布尔声明不能替代执行。R凭据/inspection用`jsonlite::write_json(..., digits=NA)`保留物理测量精度；统一缩放到最终展示尺寸时同比换算所有mm，不能只改画布元数据。

## 密集表达热图

特别密集的数据可用长方格总览，例如5000基因；`shape: dense-overview`必须显式选择，并写`density_reason`，仍量测、记录真实格比，不能声称正方格。当前自动路由只在**实际展示**行或列>200时开放此选项；200是BioFigure的保守路由默认值，不是期刊标准或用户指定的科学阈值。行列均≤200仍要求square；原始5000行筛成30行、按模块汇总成20行，也按最终小矩阵检查。

使用MAT-EXPR-DENSE-001时保留全部展示数据，body可栅格化，文字/树/注释矢量；按预先定义模块/聚类分片，隐藏大多数行名，只按规则标少量行。逐格描边产生摩尔纹时禁用。需要逐格阅读时另给局部方格图；若用户另要求全量每格正方，只能超长图、分块或分页，并先说明物理尺寸冲突。

检索矩阵 Pattern 必传 `--rows` 与 `--columns`；规模超出卡片范围即从 eligibility 排除，不能只降排序。

共同规则：同一行集合联排只计算一次顺序；记录distance/linkage/seed/order。分类色带默认≤3 mm，名称用矩阵外图例；图例置于矩阵外；颜色参数化，同一颜色不兼任group与module。无总标题、panel letter或画布说明。依据：[ComplexHeatmap](https://jokergoo.github.io/ComplexHeatmap-reference/book/a-single-heatmap.html)。
