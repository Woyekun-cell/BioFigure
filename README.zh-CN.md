<div align="center">

[English](README.md) · 中文

<img src="docs/assets/biofigure-mark.svg" width="100" height="74" alt="">

# BioFigure

**可编辑、可复现的科研图。**

给绘图助手一份数据和研究问题。BioFigure 帮它选图、写 R 或 Python 脚本，再核对导出的成图。

[**打开在线图库 →**](https://woyekun-cell.github.io/BioFigure/)

[**macOS 安装**](#macos) · [**Windows 安装**](#windows)

</div>

<a id="快速开始"></a>

## 安装本机图库

需要 Python 3.10+。点对应代码块右上角的复制图标，再粘贴运行。图库装到桌面后会在浏览器打开。

### macOS

粘贴到 **终端**运行。[查看 macOS 脚本](tools/install-gallery.sh)。

```bash
setup=$(mktemp -t biofigure-gallery) &&
curl -fsSL https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.sh \
  -o "$setup" &&
sh "$setup"
```

### Windows

粘贴到 **PowerShell** 运行。缺 Git 时通过 WinGet 安装。[查看 Windows 脚本](tools/install-gallery.ps1)。

```powershell
& {
  $url = 'https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.ps1'
  $setup = Join-Path $env:TEMP 'BioFigure-gallery.ps1'
  Invoke-WebRequest -UseBasicParsing $url -OutFile $setup -ErrorAction Stop
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File $setup
}
```

<a id="updating-biofigure"></a>

<details>
<summary>如何再次打开或更新</summary>

打开桌面的 **BioFigure** 文件夹。macOS 双击 `Open BioFigure.command`，Windows 双击 `Open BioFigure.cmd`。

[查看已有安装的更新方法](docs/FIGURE-GUIDE.zh-CN.md#updating-biofigure)

</details>

## 图库里的图

[<img src="gallery/assets/5733d1858b9d509cb309.webp" width="760" alt="左侧为 Hi-C 接触矩阵，右侧为按同一位置对齐的信号轨道。">](https://woyekun-cell.github.io/BioFigure/)

Hi-C 接触图与按基因组位置对齐的多组学轨道。 [更多图库示例](docs/GALLERY.md)

## 你可以用它做什么

- **按数据选图**。用数据结构或科研问题搜图库，图卡附可用的代码、数据与来源。
- **画图和改图**。用 R 或 Python 生成图形，保留绘图数据、脚本和可编辑导出。
- **整理个人图库**。并排比图、导入和点星，把喜欢的画法留作以后参考。

<a id="安装与使用"></a>

## 进一步使用

[Agent 接入与示例](docs/FIGURE-GUIDE.zh-CN.md#快速开始) · [中文手册](docs/HANDBOOK.zh-CN.md) · [方法与验证](docs/FIGURE-GUIDE.zh-CN.md#验证与适用边界)

[设计来源](docs/DESIGN-SOURCES.md) · [版本下载](https://github.com/Woyekun-cell/BioFigure/releases) · [交流反馈](https://github.com/Woyekun-cell/BioFigure/discussions) · [![BioFigure 3.9.4](https://img.shields.io/badge/BioFigure-3.9.4-28527A)](https://github.com/Woyekun-cell/BioFigure/releases)
