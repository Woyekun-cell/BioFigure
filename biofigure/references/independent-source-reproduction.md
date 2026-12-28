# 原作者 renderer 未公开时的独立复现

仅显式 `reference_mode: reproduction` 的 `primary-source-lock` 可声明 `independent_reproduction`，范围限定“原作者数据＋独立视觉实现”，不能宣称执行原作者 renderer。未声明此合同的锁（包括 legacy）仍要求 `figure_asset/author_code/source_data`。以下合同恰含四字段；空、未知或矛盾值拒绝：

```yaml
independent_reproduction:
  code_availability: not_found_in_audited_public_sources
  author_renderer_executed: false
  scope: source-data-visual-reimplementation
  limitation: "具体说明已检索版本及原 renderer 缺口"
source_mapping:
  - panel: E  # 与 primary_source.panel 完全一致
    source_data: source_data
    implementation: independent
```

`source_files` 必须哈希绑定 `figure_asset`、`source_data`、`code_search_evidence` 三角色的真实文件，禁止伪填 `author_code` 角色或 mapping 字段。审计文件必须为 JSON：`finding: figure_renderer_not_found`；`paper` 的 `doi/title` 与 primary_source 相同；`figure_panel` 为对应 `figure/panel`；`audited_sources` 是非空数组，每项含公开 `url`、非空 `revision`、`searched_paths_or_count`（正整数文件数或非空路径数组）。无审计、布尔声明、异文异图审计或哈希漂移均不放行。

此合同不适用于 original/reference-guided，不替代原图查看、真实数据、CP2、科学质控、字体、几何或终审。来源代码缺口与视觉差异必须留在最终 benchmark 的验证范围中；新输入仍重新验证。
