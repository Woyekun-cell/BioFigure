# 个人图库与偏好维护

## 静默学习与个人收藏

- 用户明确指定或反复修改的视觉设置记作 `request`；本次独立选择、已在最终绘图参数核实的特征记作 `output`。原封套用的模板、期刊规定、上次学得的默认、未采用的草稿均不计。沿用同一 task ID 处理返工。每个图族、每个特征分别统计最近五个有信号的不同任务：同一值获得三次明确要求，或在其中四次出现，自动用于下次；后来的习惯按同一规则更新。静默写入，无需确认或通知。
- 主绘图 Agent 或既有反馈 Agent 用 `python3 <Skill根>/scripts/personal_style.py observe --family time-series --task <稳定任务ID> --feature point_emphasis --value points --source request`。已经按最终渲染核定时可用 `--source output`。当前结构化特征为 `point_emphasis`（points/balanced）、`grid`（light/none）与 `legend_position`（top/right/bottom/left）。仅记录审美设置；一张图的实验单位、配对、统计和出处总从任务输入核实。
- 当前任务设计与明示要求优先。需要选参考时，prepare 可读匹配图族的个人设置和最多三个已星标的参考指针。只用星标图作审美线索，可附用户喜欢的特征标签。使用同一份本地 SQLite，环境变量 `BIOFIGURE_PERSONAL_DB` 可切换个人库。
- 完成绘图只交付到项目输出目录。只有用户说收藏、保存到个人图库或导入参考时才收图。使用 `python3 <Skill根>/scripts/personal_style.py import <图片> [--family <图族>] [--star] [--tag <风格描述>]`，已有参考可用 `star <ID>` 或 `unstar <ID>`。macOS 可主动运行同一脚本的 `pick` 打开系统选图框并点「★ 喜欢并导入」；日常绘图保持后台。导入按内容去重，原图与项目数据留在原处。

## 日常命令

一次要找多种图时可重复传入 `--query`，例如 `biofigure find --cards --query "环形系统树" --query "分面配对点图"`。返回按提问顺序排列的 JSON 数组，每题最多三张预览，未命中保留空结果。整批共用一次图库快照，选定后仍按单个 ID 获取代码与数据。单次查询的命令和展示方式不变。

`biofigure` 是可选 PATH 快捷命令，下列示例也可用 Skill 根下的 `bin/biofigure`。图片、请求文件和输出目录均相对于调用者当前目录。命令通过共享的个人 SQLite 协作；默认位于 `~/.local/share/biofigure/personal.sqlite`，主动收藏的图片保存在该文件旁边的 `personal.sqlite.images/`。备份个人图库时保留两者。按项目或用户隔离时，给各宿主设置相同的 `BIOFIGURE_PERSONAL_DB` 绝对路径。

| 意图 | 调用 |
|---|---|
| 导入参考并标记喜欢的部分 | `biofigure gallery import "参考图.png" --star --tag "图例在底部"`，返回可复用的图卡 ID |
| 找回用过的图 | `biofigure gallery recent` 读取本档案最近 100 个图卡 ID、使用阶段和时间。交接、导出、重绘或复跑成功后更新。仅看候选图不更新，使用记录与收藏、偏好分开 |
| 查看、点星、取消星标 | `biofigure gallery list`、`biofigure gallery star 图卡ID --tag "留白"`、`biofigure gallery unstar 图卡ID` |
| 用几张参考重新设计 | `biofigure gallery brief --family time-series "保留趋势，突出原始点" "参考甲.png" "参考乙.png"`；支持任意数量的临时图片路径、个人图卡 ID、方法 ID，完整仓库也能读已构建的公开图库 ID |
| 让 Agent 自己找参考 | `biofigure gallery brief --family time-series "比较两组随时间的变化"`。返回少量匹配候选、已学设置与星标，宿主读取选中的材料、设计并验证 |
| 看当前图族习惯 | `biofigure gallery get --family time-series` |
| 运行随包模拟例 | `biofigure preview-time ./time-preview`。输出目录应为空或尚未创建；用 `--input 数据目录` 换数据 |
| 明确收藏成图 | `biofigure gallery save ./time-preview` 核对预览哈希后入库；其他成图传文件，如 `biofigure gallery save 图.png --family matrix` |

时间预览包含原始绘图表、设计、[示例代码和来源](../examples/personal-time-response/method.json)。自有数据按示例提供 `plot_data.csv` 与 `design.json`，逐行给 observation_id、subject_id、group、time、value，声明重复或独立取样与组别配色。结果包括 PDF、PNG、分组汇总表、实际连线表和 checks.json。它检验描述性图层、采样设计与实际数据的一致性。正式投稿图继续走 prepare、CP2、实际成图审阅与 CP4。

## 全库检索与材料

本机主档案自动查询正式目录、个人已登记图和项目活动成图。项目来源为 `docs/reproductions/catalog.json` 的 `focused`，按稳定 ID 补入图型和标签。每次查询读取当前记录，新增的已登记成图无需发布。独立档案及指定目录隔离项目内容。项目文件夹中的试稿、历史变体、未登记散图、仅有方法记录的案例不自动算主卡。新定稿按上面的归档规则登记。用户隐藏或否决的图不经其他来源重新推荐。

用 `biofigure find --cards --inventory` 查询统计与全部 ID。界面可见卡数为正式与个人记录扣除隐藏项。检索额外合入项目成图，按 ID 和同图哈希建立别名。整图、拆分面板和同主题不同版本保留各自范围。缓存只负责定位图片。清点登记记录不依赖下载。预览逐张校验，无法打开时保留缺项提示。

用 `biofigure find --cards --inventory --reusable-only` 筛选有脚本和配套表或脚本内置数据的记录。取 `preferred_lookup_id` 执行 `biofigure find --cards --case-id ID --handoff`。真实运行前再核图码、数据和所需环境。外部输入、仅图片、可编辑源稿及材料不全单列。先按已选 ID 核对，禁止用他图的代码替换。仅凭文件齐全不能声称复现成功。

## 缓存与更新

- 新安装可执行 `biofigure gallery-sync --index-only` 预取目录。只复制了 Skill 文件夹时，首次查图或打开本机图库会自动初始化。索引和界面文件保存在档案旁的 `gallery/<档案名>/`，与 Skill 的代码目录分开。
- 一般使用时，桌面图库和 `find --cards` 共用同一档案的检查时间，五分钟内复用同一索引。检查失败时保留原目录，一分钟后可重试。首次使用要能连到官网。强制刷新用 `--refresh`。指定 `--gallery-dir` 或 `--site` 只读指定目录。
- `biofigure find --cards --inventory` 只查清单。关键词留在本机。查图时获取候选缩略图，按 ID 选中后才取该图的绘图文件。固定到项目提交的外部资源按登记的 SHA-256 校验并缓存，保留图卡与文件的对应关系。个人图片、隐藏、星标和偏好不上传。
- 完整部署优先使用本机已核验的图、脚本和输入。只装 Skill 时，已核验的单图材料可重复使用。缺件需访问对应的在线来源，无法取回时保留已找到的材料并报告缺件。
- `biofigure find --cards --offline` 与 `biofigure gallery-web --offline` 仅用本机文件。设 `BIOFIGURE_OFFLINE=1` 可停止默认的图库联网检查。维护者用发布回执安装的完整图库默认只读本机，继续用原发布流程更新。新命令不会将它切换成按需缓存。

## 网页图库与反馈调度

Windows 双击仓库根目录下的 `Open BioFigure.cmd`。macOS 可双击 `Open BioFigure.command`，或在 macOS/Linux 终端运行 `sh biofigure/bin/gallery-local`。本机地址为 `http://127.0.0.1:18807/BioFigure/`。本机版可提问、收藏、选图、编辑图卡和执行重绘。按需缓存模式启动时会按间隔检查官方图库更新，也可点击「同步官方图库」再次检查。图片和公开材料按需缓存。联网检查失败时继续使用上一次的本机目录。可用 `--offline` 跳过联网，或用 `--site <目录>` 打开独立的本地目录。

用「导入个人图片」上传 PNG、JPEG 或 WebP，图卡会出现在「个人图片」分类，可参与比较和提问。导入保留文件原件，同一图片按内容去重。个人图片、星标和修改保存在本机档案，官方图库同步只更新公共示例。重绘仍需目标图的绘图脚本和数据。

网页使用当前用户的个人 SQLite 保存 Star；隐藏图卡和修改标题、简介使用该档案旁的独立数据库。默认档案为 `~/.local/share/biofigure/personal.sqlite`。不同部署可用 `BIOFIGURE_PERSONAL_DB` 设置各自路径。新图默认保存到 `~/.local/share/biofigure/drawings/personal/`，更换档案时使用对应的独立子目录，可用 `--outputs` 指定目录。这些个人操作和产物保存在本机。

网页可选已登录的 Codex、Claude Code、Google Antigravity、Gemini CLI、OpenCode、CodeBuddy CLI，或填写 API Key。本机 CLI 可沿用各自登录和默认模型。个人 Google 账号选 Antigravity（`agy`），Gemini API 则使用 Google 发放的 API Key。兼容 API 可自定义服务地址与模型。优先使用 PATH 中的 CodeBuddy CLI，也支持含完整 CLI 的 WorkBuddy 应用包。连接配置随个人档案保存，Key 存在本机 `personal-host.json`，权限为 `0600`。协议和地址未变时，留空可保留 Key。更换地址需重填 Key。

每次提问保留所选图 ID 和来源，最多附 12 张缩略图。按需联网时，只取前 12 张官方参考的配套材料。重绘时取目标图的配套材料，其余图供视觉参考。选择修改方案并点击执行后，所选服务使用原脚本和绘图输入重绘，返回 PNG、PDF、可编辑脚本和本次检查文件。多图时指定要修改的主图。可基于上次结果继续修改，刷新页面后恢复任务。原始材料缺失或运行失败时显示具体原因。结果是待审预览，科研与视觉验收按当前成图进行。

Windows 的本机 CLI 连接使用 PATH 中的原生 `.exe`。API 问答只开放读取所选材料的工具；API 重绘仅写本次任务目录，脚本通过 macOS `sandbox-exec` 或 Linux `bwrap` 运行，禁网络并限制文件访问。Windows 的 API 模式可问答，API 重绘需要上述沙箱环境。API 模型需支持对应协议的图像与工具调用；服务端拒绝或能力缺失会显示错误，不切换模型。

Personal Agent 可按时间调用 `biofigure gallery changes --after <上次游标>` 查看增量，或调用 `biofigure feedback consume-gallery --store <本机反馈队列目录>` 消费一批。两端使用同一 `BIOFIGURE_PERSONAL_DB`。返回 `more: true` 时继续消费下一批。消费按个人库和事件序号去重，重跑只处理增量。星标和撤星是参考信号，设计修改保留 task 范围。绘图继续按当前输入核实科研设计。

## 扩展自己的规范

仅某个项目或期刊要求的字体、留白、图例等写进该任务的设计配置，来源标为 `journal` 或 `template`。若当前数据更适合另一种画法，给出首选及依据；数据允许时可切回个人样式。为新风格增加可执行选项时，在 `scripts/personal_style.py` 的 `FEATURES` 声明可选值，在适用的 renderer 实现，并用新数据核对实际图像和数据映射。个性化与科研验证使用各自的证据。

## 图卡归档

每次使用 BioFigure 整理科研图库，都以稳定图卡 ID 串起成图、绘图代码、实际输入和检索标签。这条约定适用于各项目的新增、换图、拆图及重新分类。

1. 看最终展示的图，沿生成该图或面板的代码找到实际读取的文件和字段。把成图、脚本、输入的路径或来源及可核验的版本记在同一张卡上。多张图共用一份数据时保留同一来源，各卡注明自己用的工作表、字段、筛选条件或面板。换图沿用原卡 ID 并更新绑定；拆出的独立面板各有 ID，保留母图关系。
2. 从已有分类选一个主图型，加能区分结构或数据含义的标签。图名写看得到的图型，研究对象和结论放在简介。仅换样本、配色的同构图按原有变体规则归档。
3. 写清输入是论文原始数据、作者处理表、软件包示例还是模拟数据。脚本内生成的数据标出生成位置和适用的随机种子；包内数据标出包、版本和对象。只有图片的条目标为视觉参考，尚未核对的输入标为待核。个人图片与偏好保存在本机。
4. 整理完回读本批变动。逐张按精确 ID 打开当前成图和对应输入，再按主图型和标签找回同一 ID。维护本地案例库时一并核对「按图型检索」和「按案例检索」。遇到旧图、仅命中学习档案、缺表或错挂邻图时，修正登记并刷新受影响的索引后再验收。
