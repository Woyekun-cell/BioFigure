<div align="center">

English · [中文](README.zh-CN.md)

<img src="docs/assets/biofigure-mark.svg" width="104" height="104" alt="">

# BioFigure

**Scientific figures with your coding agent**

Give BioFigure your data and research question. It helps your agent choose a plot, write the plotting script, assemble panels, and check the export.

[**Browse the online gallery →**](https://woyekun-cell.github.io/BioFigure/)

[**Install on macOS**](#macos) · [**Install on Windows**](#windows)

</div>

## What BioFigure can do

- **Choose a plot or reproduce a published panel.** Search by research question and data fields, then inspect the available figures, code, data, and sources. For a specific published panel, check the original data and analysis before reproducing it. Common tasks include heatmaps, single-cell embeddings and trajectories, genome tracks, enrichment, and grouped or longitudinal comparisons.
- **Draw, revise, and assemble manuscript figures.** Plot existing analysis results in R or Python. Combine related panels, including panels from different papers, while retaining their source, coordinates, and statistics. Align the page, type, and panel labels. Share a legend or scale only where it has the same meaning.
- **Build a personal gallery.** Compare, import, and star figures. Use several references in one task and carry recurring layout or palette preferences into similar work. New figures stay with the project until you ask to save them in your gallery.

## From data to delivery

1. **Provide the data and the question.** The agent checks samples, groups, pairing, and comparison direction before choosing a plot.
2. **Draw and review.** At the intended final size, check labels, legends, colors, clipping, and panel alignment. Inspect the new export after making a correction.
3. **Keep the files needed to rerun the figure.** Get a PDF or PNG with the plotting data and script. An editable vector version is available when the plot and output format support it.

Try asking your agent: “Use BioFigure to review the groups and missing values in this expression table, then make a sample correlation heatmap. Include the PDF, plotting matrix, and script.”

<a id="quick-start"></a>

## Install the local gallery

Have Python 3.10+ ready. Click the copy icon at the top right of your system’s code block and paste the command. BioFigure downloads to your Desktop and opens in your browser.

### macOS

Run in Terminal with Git available. [View the installer](tools/install-gallery.sh)

```bash
setup=$(mktemp -t biofigure-gallery) &&
curl -fsSL https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.sh \
  -o "$setup" &&
sh "$setup"
```

### Windows

Run in PowerShell. The installer reuses Git if available and installs it through WinGet if needed. [View the installer](tools/install-gallery.ps1)

```powershell
& {
  $url = 'https://raw.githubusercontent.com/Woyekun-cell/BioFigure/main/tools/install-gallery.ps1'
  $setup = Join-Path $env:TEMP 'BioFigure-gallery.ps1'
  Invoke-WebRequest -UseBasicParsing $url -OutFile $setup -ErrorAction Stop
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File $setup
}
```

<a id="updating-biofigure"></a>

**Open it again** from the Desktop `BioFigure` folder. Double-click `Open BioFigure.command` on macOS or `Open BioFigure.cmd` on Windows. [Update an existing installation](docs/FIGURE-GUIDE.en.md#updating-biofigure)

## Use it with an agent

Install the complete `biofigure/` folder in your host’s Skill directory, start a new session, and ask it to use BioFigure. You can also open Ask BioFigure in the local gallery and connect a supported local CLI or model API. Agents on the same machine can share gallery records and preferences when they use the same profile. [Agent setup and dependencies](docs/FIGURE-GUIDE.en.md#installation-and-use) · [Personal gallery guide](biofigure/references/personal-gallery.md)

<a id="installation-and-use"></a>

## Handbook and releases

[English handbook](docs/HANDBOOK.en.md) · [Public cases and validation](docs/FIGURE-GUIDE.en.md#validation-and-scope) · [Design sources](docs/DESIGN-SOURCES.md) · [BioFigure-3.9.4](https://github.com/Woyekun-cell/BioFigure/releases)
