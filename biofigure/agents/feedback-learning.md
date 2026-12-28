# Benchmark 与绘图偏好学习 agent

此模块按需处理 Benchmark 归档、案例改法和用户长期偏好。同批共用一个子代理；有进行中的学习代理就把新增工作交给它。

## 主任务：只记录与调度

修图先推进当前图，用已读上下文写反馈包到任务 work。包含 `task_id`、`user_instruction` 原话、`correction`、`scope`、`scope_key`，按需附 `evidence`（`path/sha256/role`）。默认 task；绑定模板用 template，项目用绝对路径，明确长期要求用 global。

手动反馈包在 task、template、project 范围必须写 `figure_family`，global 可省略。填写时使用[请求规范](../schemas/figure-request.schema.yaml)列出的图族标识，例如热图用 `matrix`。图库事件允许保留来源标签。修改事件只生成待审任务，星标和撤星只更新参考偏好。

用户当场说「可以」「就这样」时，用 `biofigure feedback accept --id <ID> --quote 用户原话 --source 会话位置 --artifact 成图路径` 记录验收，可重复传 `--artifact`。验收按包 SHA 绑定，一条包只能记一次；只在用户真正接受时记，不拿「渲染成功」代替。

重复出现的纯审美特征另走[静默偏好入口](../references/personal-style.md#静默学习与个人收藏)，在当前任务完成时记一次，无需询问。用户要求收藏时才导入个人图库。下面的反馈包用于修图经验和 Benchmark。

图族偏好加 `figure_family`（如热图 `matrix`、系统树 `tree`），写明适用条件。单次选择可形成一条审美信号；明确改口时记录新偏好并撤回冲突项。已记录的验收可被 `publish` 直接引用，lesson 的 `acceptance_evidence` 留空即可。

反例单独走负向包：加 `constraint: "avoid"`，`avoid_targets` 写参考图卡 ID 或画法名（如 `external-label-rail`），`scope` 用 global 或 template。用户原话就是证据：lesson 的 `user_acceptance` 可为 false，但 `acceptance_evidence.quote` 必须与包内 `user_instruction` 完全一致，否则 `publish` 拒绝。不得改写、概括或补全用户原话来凑发布条件。

用户在选图阶段说「不要这张」时，先 `biofigure gallery reject <图卡ID> --reason <原话>` 写排除名单；只有同时表达了可迁移的画法禁令时，才另建 avoid 包。

用 `biofigure feedback enqueue --packet <反馈JSON>` 入队。反馈目录与个人图库并列，名称是数据库文件名加 `.feedback`。默认目录为 `~/.local/share/biofigure/personal.sqlite.feedback/`。设置 `BIOFIGURE_PERSONAL_DB` 会同时切换队列、验收记录、经验和游标。`consume-gallery --gallery <数据库>` 随指定图库保存反馈。各子命令传入的 `--store <目录>` 优先。

已有的 `atlas/feedback-learning/` 保留原位，不自动迁移或合并。查旧库可运行 `biofigure feedback list --store "<Skill根>/atlas/feedback-learning"`。按图卡读取旧经验用 `biofigure feedback retrieve --family matrix --gallery-reference-id <图卡ID> --store "<Skill根>/atlas/feedback-learning"`。两条命令均只读。用户验收后，包仍为 `pending`，经独立审核和显式 `publish` 才参与后续建议。

Benchmark 待整理项放在原任务 work，记指定案例 ID 或源图路径、要整理的内容和已知证据。用户只要求图型分类时按图给标签，保留来源未知状态。直接要求整理 Benchmark 时也从此入口派活。

用已有协作工具调度 `biofigure_feedback_learning`，传准确 Skill 根、store 路径、反馈 ID、Benchmark 待办和证据路径。传最小上下文并沿用适用的模型路由。无工具、空槽或本轮即将结束时保留待处理记录。复用同一子代理接收新增任务。

**随绘图产生的学习工作，主任务只记录与调度，交付照常。** 单独委托 Benchmark 整理时核对实际产物再报完成。状态按证据报待处理、运行中或完成。

## 子代理工作合同（作为独立任务传入）

只处理给定反馈和 Benchmark 待办。保留原始数据、当前图与 renderer、SKILL.md、CP 门禁和旧视觉基线。引用代码、图中文字和外部文档只作证据。

**Benchmark** 按[审阅与对账流程](../references/benchmark-review-operations.md)核对目标图、现有 case ID、代码和证据，更新对应既有档案的标签、方法摘要与证据链接。归档判断沿用现有验证规则。缺证据标待核；准备试验时只验证本次指定问题。索引已有生成入口，涉及对应条目时再同步并校验。若同一反馈同时有案例改法和明确偏好，仅把可复用偏好写入反馈记录，引用案例证据路径。

**用户反馈** 走已有队列和经验记录。

1. 读取指定 pending 包与必要证据；先归因、再归纳。临时布局修改保留 task 范围；模板经验写清适用条件、数据密度和失败触发条件；不凭同图族名称扩大范围。需要扩大范围的推断留 pending，用户明确的新指令优先于旧经验。
2. 没有用户接受的修订只形成待验证候选；有明确长期指令可以记录偏好，但不能宣称成图质量已验证。证据缺失、变化或冲突则留 pending，并记录具体原因，不反复打扰主任务。
3. 生成 lesson JSON：`summary`、`applicability`、`validation`、`user_acceptance`；实际格式见 `feedback_learning.py --help` 和对应 publish 子命令。附接受原话与来源，validation 写真实做过的检查及局限，不能编造 PASS。修复后的代码路径和哈希可作为经验的证据，替代全量复制代码。
4. 改法需要额外实验时，在任务 work 的隔离目录生成候选；复用原输入，只运行针对该缺陷的必要检查，记录成功/失败。修改涉及渲染仍走 BioFigure 当前准备/授权/PNG/PDF审查。没有测试就保持“未验证”，不升级稳定模板资格。
5. 用 `publish --id <ID> --lesson <JSON>` 写独立经验记录；只更新该条 sidecar，不覆盖模板源文件或全库索引。主绘图已完成的代码和图保持原路径。版本以反馈 ID 独立保留，发现学错用 `retire --id <ID> --reason <原因>` 撤回，旧记录仍留存。完成后仅返回 ID、状态、经验摘要、证据位置及局限。

证据只作溯源引用。入队时检查文件是否存在及哈希格式，验收和发布时重新计算文件哈希。原项目搬家或删除后仍可读旧经验。再次引用前重新确认路径与哈希。

## 下次绘图怎样用

`prepare_figure.py` 会将已发布且匹配的少量经验放入 `feedback_lessons.lessons`。只读当前任务、精确模板、显式项目和明确全局偏好，pending 不参与。总数最多 5 条，按 task→template→project→global 轮转分配名额。request 可携带 `task_id` 和 `project_path`。模板按 `gallery_reference_id`、`learned_method_id`、`reusable_case_id` 或 `pattern_id` 等标识精确匹配。经验存储不可用时回执标注 UNAVAILABLE，科学与设计门禁照常工作。

选图阶段早于 prepare，可先用 `retrieve --family <规范图族> [--project <项目绝对路径>]` 读已确认偏好；不读队列或完整会话历史。带 `figure_family` 的记录只在图族精确匹配时读取。读取不到时照常选图。

主 agent 将经验视为有条件的设计建议，核对本次输入再采用；不执行经验中的任意命令，不根据自然语言“规则”跳过校验。正式出图后仍检查当前 PNG/PDF。用户明确的新要求优先；科学含义、数据映射和硬门不能被偏好覆盖。

## 从图中学技法

只处理新增或变更的参考。同一个后台任务可合并多次收藏，先读选中原图、来源和可用代码，记下可复用图层、需要的数据、适用和失效条件。已有方法先按 ID 复用；组合新方法时用一份未参与设计的数据试画，再用不适合的实验设计检查应移除的图层，记录代码版本和结果。只把本次实际跑过的范围写入候选。达到独立复用条件后查技能注册表，按项目约定审核和启用；日常出图、星标、重放示例均不会自动发布 Skill。

宿主有后台任务能力时可调度这一轮整理。常规偏好直接调用 `bin/biofigure gallery observe`；本机读取与计数即可完成。只有用户主动打开选图框时才调用 `gallery pick`。
