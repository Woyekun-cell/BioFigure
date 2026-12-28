<div align="center">

[English](README.md) · 中文

<img src="docs/assets/biofigure-mark.svg" width="104" height="104" alt="">

# BioFigure

**给科研 Agent 的绘图工具**

给 BioFigure 一份数据和一个研究问题，它帮你选图、写绘图脚本、排主图，并检查导出的成图。

[**BioFigure 官网 ↗**](https://woyekun-cell.github.io/BioFigure/?lang=zh) · [**看作品**](#作品示例) · [**让 Agent 安装**](#agent-install)

[**macOS 安装**](#macos) · [**Windows 安装**](#windows)

</div>

## 作品示例

点击任一作品，放大看图，并查它配套的代码、数据和来源。

<table>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=d96cc2d033bcdecba061&amp;lang=zh"><img src="https://woyekun-cell.github.io/BioFigure/assets/d96cc2d033bcdecba061-preview.webp" width="355" alt="多轨染色体环形图"></a><br>
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=d96cc2d033bcdecba061&amp;lang=zh"><strong>多轨染色体环形图</strong></a>
    </td>
    <td width="50%" align="center" valign="top">
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=5168e2eca7143685a182&amp;lang=zh"><img src="https://woyekun-cell.github.io/BioFigure/assets/5168e2eca7143685a182-preview.webp" width="355" alt="三角相关热图"></a><br>
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=5168e2eca7143685a182&amp;lang=zh"><strong>三角相关热图</strong></a>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="top">
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=25d5ec6cc226f381e5d2&amp;lang=zh"><img src="https://woyekun-cell.github.io/BioFigure/assets/25d5ec6cc226f381e5d2-preview.webp" width="355" alt="RNA 速度与细胞命运"></a><br>
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=25d5ec6cc226f381e5d2&amp;lang=zh"><strong>RNA 速度与细胞命运</strong></a>
    </td>
    <td width="50%" align="center" valign="top">
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=52648a7f149f858bb4c1&amp;lang=zh"><img src="https://woyekun-cell.github.io/BioFigure/assets/52648a7f149f858bb4c1-preview.webp" width="355" alt="分面箱线图与原始点"></a><br>
      <a href="https://woyekun-cell.github.io/BioFigure/?figure=52648a7f149f858bb4c1&amp;lang=zh"><strong>分面箱线图与原始点</strong></a>
    </td>
  </tr>
</table>

[浏览完整图库](https://woyekun-cell.github.io/BioFigure/?lang=zh#catalog)

## BioFigure 官网

[<img src="docs/assets/biofigure-homepage.webp" width="740" alt="BioFigure 官网的蓝色星空首页预览">](https://woyekun-cell.github.io/BioFigure/?lang=zh)

[进入 BioFigure 首页 ↗](https://woyekun-cell.github.io/BioFigure/?lang=zh)

## BioFigure 能做什么

- **按数据选图，也能按论文复现。** 用研究问题和表格字段筛选图库，查看图例、代码、数据和出处。指定原图时，先查原图实际用了哪些数据和统计，再决定哪些部分能复现。常见场景包括表达热图、单细胞降维与轨迹、基因组轨道、富集、分组比较和时序。
- **绘图、改图与主图排版。** 从已有分析结果出发，用 R 或 Python 作图。可以把几张相关图排成一张主图，即使它们来自不同论文，也保留各自的数据、坐标和来源。组图时统一画布、字号和面板编号，只有语义一致的图层才共用图例或色标。
- **建立可以反复用的个人图库。** 并排比图、导入自己的参考、点星收藏，也能选多张图一起给助手参考。你反复明确的排版或配色偏好可用于下次同类任务。成图默认留在项目目录，明确说收藏时才收入个人图库。

## 一张图怎么做出来

1. **准备输入。** 给出数据表和想回答的问题。助手核对样本、分组、配对和比较方向，再定图型。
2. **画图并检查。** 按已有代码和参考调整，从最终尺寸检查标签、图例、配色、遮挡和面板对齐。发现问题就修，再打开当次导出的图复核。
3. **带走可复算的文件。** 交付 PDF 或 PNG，并保留绘图数据和脚本。需要后续改版时，可按图型准备可编辑矢量稿。

可以直接对 Agent 说：“用 BioFigure 看这张样本表达表。先核对分组和缺失值，再画相关性热图，给我 PDF、绘图矩阵和可复跑脚本。”

<a id="快速开始"></a>

## 安装本机图库

先准备 Python 3.10+。点对应代码块右上角的复制图标，再粘贴运行。BioFigure 会下载到桌面并在浏览器打开。

### macOS

在「终端」运行，需要已有 Git。[查看安装脚本](tools/install-gallery.sh)

```bash
setup=$(mktemp -t biofigure-gallery) &&
curl -fsSL https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.sh \
  -o "$setup" &&
sh "$setup"
```

### Windows

在 PowerShell 运行。已有 Git 直接复用，缺 Git 时由 WinGet 安装。[查看安装脚本](tools/install-gallery.ps1)

```powershell
& {
  $url = 'https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.ps1'
  $setup = Join-Path $env:TEMP 'BioFigure-gallery.ps1'
  Invoke-WebRequest -UseBasicParsing $url -OutFile $setup -ErrorAction Stop
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File $setup
}
```

<a id="updating-biofigure"></a>

**选择下载范围**

新安装首次打开图库或检索图卡时会自动同步公开索引和界面文件。搜索在本机完成，只取候选图的预览。选定图卡后再按 ID 获取配套文件。桌面版与 Skill 共用当前档案的缓存。

| 用途 | 命令 |
|---|---|
| 仅更新目录 | `biofigure gallery-sync --index-only` |
| 下载所有官方图卡资源，留作离线使用 | `biofigure gallery-sync --download-all` |
| 仅检索已缓存的内容 | `biofigure find --cards --offline --query "热图"` |

全量下载需要约 1 GB 或更多空间，中断后可重复运行。外部论文、第三方下载链接和私人图片不在下载范围内。维护者已安装的完整发布版仍按原流程更新。

**再次打开**　双击桌面 `BioFigure` 文件夹里的启动文件。Mac 用 `Open BioFigure.command`，Windows 用 `Open BioFigure.cmd`。[更新已有安装](docs/FIGURE-GUIDE.zh-CN.md#updating-biofigure)

<a id="agent-install"></a>

## 在 Agent 里使用

**复制这一行，发给你的 Agent。**

```text
请先读安装指南 https://github.com/Woyekun-cell/BioFigure/blob/main/docs/FIGURE-GUIDE.zh-CN.md#安装与使用 ，再从 Woyekun-cell/BioFigure 下载完整的 biofigure/ 文件夹，安装到当前宿主识别的 Skill 目录。核对 SKILL.md、脚本和配置都在，用已安装的 Python 执行 python3 <安装后的Skill目录>/bin/biofigure gallery-sync --index-only，并告诉我安装路径和索引是否就绪。离线时推迟到首次查询。
```

将完整的 `biofigure/` 文件夹装到宿主识别的 Skill 目录，然后开一个新会话，说“用 BioFigure 画图”。也可以从本机图库使用 Ask BioFigure，按需要连接支持的本机 CLI 或模型 API。同一台机器上，指向同一档案的 Agent 可以共用图库和偏好。[接入与运行环境](docs/FIGURE-GUIDE.zh-CN.md#安装与使用) · [个人图库使用说明](biofigure/references/personal-gallery.md)

<a id="安装与使用"></a>

## 手册与版本

[中文手册](docs/HANDBOOK.zh-CN.md) · [公开案例与验证](docs/FIGURE-GUIDE.zh-CN.md#验证与适用边界) · [设计来源](docs/DESIGN-SOURCES.md) · [BioFigure-3.10.0](https://github.com/Woyekun-cell/BioFigure/releases)
