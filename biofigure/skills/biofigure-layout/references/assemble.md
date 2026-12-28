# 已有面板的矢量拼版

已有可编辑绘图源码时，优先在原后端重排。仅有成品单页 PDF 时，可用随附 Python 脚本等比置入。它接受的每张 PDF 应已完成白边、图例和数据区的检查。位图面板拼入后仍是位图；如需要修改文字、比例尺或图例，回到源稿。面板字母在装配阶段由原后端加在预留槽内，或作为独立的单页矢量素材置入。脚本只放置已有对象。

在素材旁写任务自己的 JSON。左上为原点，单位 mm；高由 PDF 可见页框的宽高比决定。下例的两张素材各为 2:1，宽 85 mm 时高 42.5 mm。

```json
{
  "canvas_mm": [183, 49],
  "equal_panels": [{"direction": "row", "ids": ["a", "b"]}],
  "panels": [
    {"id": "a", "pdf": "context.pdf", "x_mm": 4, "y_mm": 3, "width_mm": 85},
    {"id": "b", "pdf": "measurement.pdf", "x_mm": 94, "y_mm": 3, "width_mm": 85}
  ]
}
```

同规格比较用 `equal_panels` 指定横排 `row` 或纵列 `column`。可同时声明多排、多列。借鉴 [Baker 组的对齐审查](https://github.com/baker-laboratory/baker-lab-figure/blob/ee5aaa47060ed116d7ae2d2429761ae6ab07f9e0/references/qa-contract.md#automatic-multi-panel-alignment-gate)，本工具只量最终置入的页框。两条对齐边、宽、高或重复间距的极差超过 1.5 pt（约 0.53 mm）时停止输出。跨栏图、刻意不同宽度和局部放大图可省略此项。另看轴框、面板标签、结构主体及其相机比例。

从任意工作目录运行，用子 Skill 的实际路径代入。素材相对 JSON 定位。Python 环境需已有 pypdf 4 或以上，源码组装可沿用 R / Python 的现有工具。

```sh
python3 "<子 Skill 路径>/scripts/assemble_pdf.py" layout.json figure.pdf
```

脚本会列出置入尺寸和相对原稿的缩放倍率，并拒绝越界、页框重叠、多页输入、注释层或覆盖现有输出。需要嵌图时先在所属面板的源稿中完成。用源字号乘倍率核对终尺寸；检查图内已有白边、绘图区基线、面板编号、图例与数据映射。页框检查不能检测页内遮挡或挑出冗余图例，正式交付仍需 BioFigure 当前图件的审查。

借鉴上游的毫米定位、等比置入、保留母稿与实看导出的做法。这里按投稿版心排，组装工具可在后台运行，无 Adobe 依赖。[Illustrator 项目](https://github.com/WuLin0919/illustrator-nature-layout) · [上游排版说明](https://github.com/WuLin0919/illustrator-nature-layout/blob/main/references/layout-workflow.md)
