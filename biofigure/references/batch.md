# 批量绘图

仅在多张图的模板、输入和依赖已明确且可独立执行时使用。选图、读原脚本、字段映射和逐图审查沿用原流程。同图不同格式放在一个任务中。依赖上游结果的图分批运行。不要把图卡 ID 猜成内置示例，也不要用示例数据替代用户数据。

## 调用

在工作目录创建 jobs.json。以下仅为内置模拟数据的运行示例。

```json
[
  {"id":"markers","case":"bubble","formats":["png"]},
  {"id":"matrix","case":"heatmap","formats":["png"]}
]
```

```sh
biofigure batch --manifest jobs.json --output run-01 --workers 2
biofigure batch --retry-failed run-01/batch.json --output retry-01
```

每个 ID 唯一，仅用英文字母、数字、下划线、短横线，以字母或数字开头。相对路径从清单所在目录解析。输出目录必须新建。默认导出 PNG 和 PDF。可选运行方式如下。

- auto 默认同时运行至多两个独立任务，单任务或含 dense-heatmap 的批次串行。内存紧张时用 --workers 1。每个子任务限制常见数学库的线程数。
- --engine process 直接并发启动原入口。--engine serial 用于基线和排错。
- --engine mirai 用本机 R 的 mirai_map 分配独立任务。通过 .args 传解释器路径，显式传每个任务的工作目录与参数。R 包、函数和数据由各渲染脚本自行加载，避免共享工作区。工作进程只负责任务调度，原脚本仍在独立进程内运行。需要 jsonlite、mirai 和本机进程通信权限。可用标准 R 库或项目 work/biofigure-r/<R主.次版本>/library。启动失败检查 scheduler.log，不自动重放可能已经消耗授权的任务。无需 mirai 时直接使用 auto。

## 支持范围

- case 支持 boxplot、heatmap、dense-heatmap、bubble、volcano、synteny、phylogeny。外部 CSV 仅 boxplot 沿用现有接口，同时传 input、experimental_unit、independence（仅 confirmed independent，字段值 independent）及 value_unit。每张图独立分析、校验 CP2、签发和消费授权。
- 固定图库复跑使用 {"id":"flow","gallery_id":"2eb71071699bc702458b"}。另支持 cc93616437c3e7145a41。需要本机原归档（公开安装包不附该私有工作目录），使用原归档核验条件。
- 已审阅的本地 R 模板可通过原 Benchmark 入口换表复跑。例如 {"id":"set1","contract":"contract.json","script":"render.R","inputs":{"data.csv":"tables/set1.csv"}}。inputs 的键是脚本预期相对路径，值是来源。脚本在自己的输出目录读取输入，将图写入 results/。只对已核查且不写共享文件的本地脚本显式加 --trusted-benchmark，重试也要加。工作目录隔离不能限制任意 R 代码访问文件。此模式仅供 Benchmark，不能替代正式绘图授权。脚本含随机步骤时在脚本中明确种子。

## 结果

batch.json 按清单顺序列出结果。每个 ID 有独立的 stdout.log、stderr.log 和 output/。任一图失败时退出码 1，参数或调度错误退出码 2。修复输入或依赖后只重试失败项。若更改了清单字段，用修正后的失败项清单新跑。逐图打开当前导出，核对字体、映射、图例和版面。渲染成功或 Benchmark 运行结束均不代表审阅通过，不自动上传图库。

设计参考 [Charlie Gao 的 r-mirai](https://github.com/posit-dev/skills/blob/main/r-lib/r-mirai/SKILL.md) 和 [mirai_map 文档](https://mirai.r-lib.org/reference/mirai_map.html)。
