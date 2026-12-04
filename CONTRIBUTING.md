# 贡献指南 / Contributing

感谢你帮助改进 BioFigure。一般讨论、参考图分享和方向建议请进入 [GitHub Discussions](https://github.com/Woyekun-cell/BioFigure/discussions)；能够复现的问题和明确需求请使用对应的 Issue 表单。<br>
Thank you for improving BioFigure. Use [GitHub Discussions](https://github.com/Woyekun-cell/BioFigure/discussions) for open-ended ideas and visual references, and the matching Issue form for reproducible problems or concrete requests.

## 提交内容 / What to include

图型建议请说明科学问题、图的角色、数据结构、期望后端、交付格式和可公开访问的参考来源。成图问题请附最小代码、依赖版本、输出尺寸、字体解析结果和去敏后的截图。请清楚区分真实数据、模拟数据与示意内容。<br>
For a figure request, describe the scientific question, figure role, data topology, preferred backend, deliverable, and a publicly accessible reference. For rendering problems, include minimal code, package versions, output size, font resolution, and a redacted screenshot. Clearly distinguish measured, simulated, and schematic content.

请勿提交患者标识、未公开研究数据、访问令牌、受限数据库内容或无权再分发的代码与图片。可以用最小模拟数据复现布局问题。<br>
Do not submit patient identifiers, unpublished research data, access tokens, restricted database content, or code and images you cannot redistribute. A minimal simulated dataset is suitable for reproducing layout problems.

## 代码贡献 / Code contributions

1. Fork 仓库并创建范围明确的分支。
2. 保持 R 优先、后端锁定、固定随机种子、纯白背景和真实字体检查。
3. 新增 Pattern、Renderer 或 Critic 时同步更新索引、schema 与测试。
4. 运行 README 中的验证命令，并实际查看目标尺寸下的 PNG。
5. Pull Request 说明科学用途、设计变化、验证证据和已知边界。

1. Fork the repository and create a narrowly scoped branch.
2. Preserve R-first routing, backend locking, fixed seeds, white backgrounds, and real font checks.
3. Update indexes, schemas, and tests when adding a Pattern, renderer, or critic.
4. Run the README validation commands and inspect the PNG at its target size.
5. In the pull request, state the scientific use, design change, validation evidence, and known limits.

维护者会按科学正确性、可复现性、版面质量、来源许可和维护成本评估建议。参考图用于提取视觉原则，提交者仍需提供来源链接并遵守原始许可。<br>
Maintainers evaluate proposals for scientific correctness, reproducibility, layout quality, source licensing, and maintenance cost. Reference figures may guide visual principles; contributors must still provide source links and respect the original license.

## 可编辑图卡 / Editable gallery figures

在公开图廊的 `gallery.json` 中沿用普通图卡字段，给卡片加上 `editable.svg`，填入相对图廊根目录的矢量文件路径。图廊和共用编辑页都会读取这条记录。若卡片预览和高清原图不同，另填 `editable.original`；有署名文件或原生幻灯片时可填 `editable.attribution` 和 `editable.pptx`。用稳定的卡片 ID 打开详情并点击 **Open editable figure**，检查原图、对象组和下载。后续新增案例沿用这套版式。

For a published gallery card, set `editable.svg` in `gallery.json` to its SVG path relative to the gallery root. **Open editable figure** opens the shared editor for that card. Set `editable.original` when the full-size original differs from the card image. The same record can link credits and a source deck through `editable.attribution` and `editable.pptx`.

[可编辑画廊](https://woyekun-cell.github.io/BioFigure/figures/graphical-abstracts/?view=gallery&lang=zh) 自动读取带有 `editable.svg` 的公开图卡。为新图提供轻量 `thumbnail`。发布前可在含 Pillow 的环境、从 `gh-pages` 站点根目录运行 `python3 figures/graphical-abstracts/build_previews.py`，一并提交生成的预览与页面，新访客即可在完整目录送达前看到这一批图。高清原图和可编辑 SVG 使用各自的原始文件。

The [editable gallery](https://woyekun-cell.github.io/BioFigure/figures/graphical-abstracts/?view=gallery&lang=en) discovers published cards from the same catalog. Supply a lightweight `thumbnail`. To refresh the first paint before publishing, run `python3 figures/graphical-abstracts/build_previews.py` with Pillow from the `gh-pages` site root and commit the generated previews and page together. The full-resolution original and editable SVG remain available from the editor.

整座公开图库的卡片共用轻量预览。更新图卡或替换图片后，在 `gh-pages` 站点根目录运行 `python3 tools/build_card_previews.py .`（Pillow），把新预览、索引、离线快照及更新后的首页一起发布。此命令一次处理整个目录。进入「图形摘要」时，文件筛选器右侧的「可编辑画廊」可直接打开可编辑集合。

After adding or replacing artwork, run `python3 tools/build_card_previews.py .` with Pillow from the `gh-pages` site root. Commit the new previews, indexes, offline snapshot and updated homepage together. This refreshes the entire atlas. In the Graphical abstracts category, **Editable gallery** sits beside the file filter.

## 公开版与本机图库 / Public and local galleries

- 更新官方图名时，在上游图录按稳定图卡 ID 审校中英文短图型名，发布到 `gh-pages` 的 `gallery.json`。本机从同一图录同步并显示 `chart`。保留用户本机保存的个人图和图卡编辑。
- 分页、筛选或图库导航有变更时，同一批核对公开图谱与本机入口。本机的 `biofigure/web/gallery-pages.js` 和 `gallery-pages.css` 与站点根目录共享同一实现。改动这两个文件时，两处同步，随本机客户端发行。发布前从待上线的 `gh-pages` 提交逐字节核对。

```sh
git fetch --no-tags origin gh-pages
for file in gallery-pages.js gallery-pages.css
do
  git show "FETCH_HEAD:$file" | cmp - "biofigure/web/$file" || exit 1
done
```

- 分别打开公开站和本机图库，用同一批稳定 ID 核对双语图名。在桌面和窄屏验证每页 12 张、直达页码、返回和关闭详情、筛选回首页及末页。用干净临时档案验证官网同步，保留本机收藏、个人图与编辑能力。
- 本机运行文件变更随稳定版发布。验收时用上一个稳定版运行 `biofigure update`，确认能发现更新。已有安装按原方式升级。

Use the published `gallery.json` as the shared name feed. Review bilingual chart-type labels by stable ID and preserve personal edits. Keep the two pagination files identical on Pages and in the installed runtime. Verify the titles, 12-card pages, direct page links, browser Back, modal return, filter reset and the final page on desktop and mobile. Ship local runtime changes in a stable release and verify that the previous stable version sees the update.
