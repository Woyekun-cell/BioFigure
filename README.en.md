<div align="center">

English · [中文](README.zh-CN.md)

<img src="docs/assets/biofigure-mark.svg" width="100" height="74" alt="">

# BioFigure

**Scientific figures you can edit and reproduce.**

Give your coding agent a data table and a research question. BioFigure helps it choose a figure, write the R or Python code, and check the export.

[**Explore the online gallery →**](https://woyekun-cell.github.io/BioFigure/)

[**Install on macOS**](#macos) · [**Install on Windows**](#windows)

</div>

<a id="quick-start"></a>

## Install the local gallery

Requires Python 3.10+. Use the copy icon in the top-right corner of the code block, then paste it into your terminal. The gallery installs on your Desktop and opens in your browser.

### macOS

Run in **Terminal**. [View the macOS script](tools/install-gallery.sh).

```bash
setup=$(mktemp -t biofigure-gallery) &&
curl -fsSL https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.sh \
  -o "$setup" &&
sh "$setup"
```

### Windows

Run in **PowerShell**. If Git is missing, the script installs it through WinGet. [View the Windows script](tools/install-gallery.ps1).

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
<summary>Reopen or update the local gallery</summary>

Open the **BioFigure** folder on your Desktop. Double-click `Open BioFigure.command` on macOS or `Open BioFigure.cmd` on Windows.

[Update an existing installation](docs/FIGURE-GUIDE.en.md#updating-biofigure)

</details>

## From the gallery

[<img src="gallery/assets/5733d1858b9d509cb309.webp" width="760" alt="Multitrack Hi-C figure. Contact map on the left and aligned signal tracks on the right.">](https://woyekun-cell.github.io/BioFigure/)

Hi-C contact map with aligned multi-omics tracks. [More examples](docs/GALLERY.md)

## What you can do

- **Find a figure** using your data shape or research question. The gallery links available code, data, and sources.
- **Build or revise it** in R or Python with the plotting data and editable output kept alongside the script.
- **Keep references** in your local gallery. Compare, import, and star figures for future work.

<a id="installation-and-use"></a>

## Documentation

[Agent setup and examples](docs/FIGURE-GUIDE.en.md#quick-start) · [Handbook](docs/HANDBOOK.en.md) · [Methods and validation](docs/FIGURE-GUIDE.en.md#validation-and-scope)

[Design sources](docs/DESIGN-SOURCES.md) · [Releases](https://github.com/Woyekun-cell/BioFigure/releases) · [Feedback](https://github.com/Woyekun-cell/BioFigure/discussions) · [![BioFigure 3.9.4](https://img.shields.io/badge/BioFigure-3.9.4-28527A)](https://github.com/Woyekun-cell/BioFigure/releases)
