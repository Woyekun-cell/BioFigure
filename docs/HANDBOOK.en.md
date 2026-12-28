# BioFigure 3.10.0 Full Handbook

[Update an existing installation, manage notices and search offline](../README.en.md#updating-biofigure)

## 3.8.0 public distribution scope

The [public case manifest](../biofigure/public-cases.json) separates 13 executable entries and two reference-only DPM records. Executable entries comprise seven first-party synthetic examples, two Cannabis cases, Planarian, OHCA, Sankey and OncoPrint. OncoPrint retains all 12×144 cells in three native 12×48 square-cell bodies; its current fixed-input macOS execution and PNG/PDF outputs were reviewed afresh. Historical qualification is not inherited. The 454 learning records organize figure types, design approaches and source references into a searchable methods catalog. Available materials and execution entry points are listed in each record.

The default portable dependency profile covers the seven new examples and OncoPrint; all-public adds specialist R packages required by retained cases. Cannabis requires pinned BUSCOplot source; OHCA requires existing HiContacts/HiCExperiment dependencies and a hash-pinned RDS. Commit locks and sources are linked from the [README installation instructions](../README.en.md#installation-and-use) and case execution configuration. macOS has been executed; Linux and Windows remain unverified. A fresh Python environment still uses existing R packages and Arial, so it is not a fresh operating-system acceptance test. Execution, material audits, source fidelity, current PNG/PDF inspection and user approval remain separate states.


Dependency profiles `portable` and `all-public` enforce R 4.6.1, Bioconductor 3.23 and the locked top-level versions. `all-public` also installs verified pinned author packages and specialist dependencies. Only the explicit R library is modified; set the same `R_LIBS_USER` for rendering. Public PDF exports use one exact-font/Ghostscript interface. See the [platform-validation guide](PLATFORM-VALIDATION.md) for actual Windows/macOS runs and output-review status. Fonts are not bundled, and completed setup does not certify either platform.

## 1. Scope

BioFigure connects a research question, existing analysis results and figure design to produce reproducible figures that are easy to refine. Raw NGS analysis happens upstream; chart selection, visual encoding and layout follow the meaning of the data and the requirements of the journal.

## 2. Entry point and dynamic routing

`biofigure/SKILL.md` is the concise entry point. Every new, reproduced, or revised figure first runs `scripts/prepare_figure.py`, which searches the reproduction corpus, top-journal atlas, SciDraw, capability graph, and method/package contracts, then writes a content-hashed receipt. The Design Spec and CP2 must bind that receipt and the selected method ID. `manifest.yaml` then routes across biological domains, scientific roles, one backend, and one delivery target. A retrieval hit does not prove that the source was read or the figure validated.

Domains cover transcriptomics/metabolomics/multi-omics, single-cell/spatial, chromatin, genome variation, phylogeny/synteny/gene families, imaging assays, machine learning, mechanisms, and multi-panel figures. Roles cover QC, discovery, comparison, structure, mechanism, validation, prediction, and robustness/model evaluation.

## 3. Scientific contract

`static/core/contract.md` constrains every downstream module. Before rendering, BioFigure records the central claim and its boundary; biological entities and relationships; experimental, statistical, and replicate units; coordinates, units, transformations, filters, missing values, and uncertainty. A non-statistical figure must still state why statistics do not apply. Missing measurements may only be represented by an explicitly labelled schematic or simulation.

Imaging figures retain scale-bar, exposure, sampling, and representative-image boundaries. Machine-learning figures check train/validation/test separation, leakage, calibration, and external validation. Genome figures check assembly versions, coordinate conventions, strand, ID mapping, and homology. Every edge in a mechanism diagram requires an evidence level; association cannot be promoted to a proven mechanism.

## 4. Pattern retrieval and Atlas evidence

`patterns/` currently indexes 19 reusable designs, including volcano, raw-point distributions, square heatmaps, PCA, single-cell dot plots, chromatin signal views, enrichment, multi-omics factors, tree-plus-gene-structure, chromosome density, synteny, and multi-panel evidence chains. A Pattern records applicability, hierarchy, encoding, layout, optional components, risks, and renderer options. It does not contain the measurements of a specific study.

`atlas/` stores evidence for Patterns. The curated top-journal corpus is the primary layer; SciDraw supplies optional design candidates. A webpage image, title, and code link must belong to the same card. Association does not imply scientific or visual approval. Evidence preference is author code or an official vignette, then a paper figure with Source Data, then image-only inspiration. Retrieved, read, executed, visually inspected, and human-approved are separate states.

## 5. Figure Design Spec

`schemas/figure-design-spec.schema.yaml` requires the following before coding: task and message; data and biology contracts; backend and delivery locks; preflight receipt ID and selected method case; candidate and selected Patterns; reference observations and rejected elements; hierarchy, encoding, annotation, legend, and palette semantics; renderer and physical size; layout slots; resolved font file; allowed text; white background; and inspection plan. An invalid Spec or CP2 receipt binding blocks renderer code.

## 6. Renderers and components

`renderer-registry.yaml` registers 18 backends. R defaults to ggplot2, ComplexHeatmap for matrices, ggtree for trees, and gggenomes/circlize for genome and synteny layouts. Seurat plus custom ggplot supports R-native single-cell work. The Python fallback registry includes matplotlib, seaborn, Scanpy, pyGenomeTracks, and pyGenomeViz; registration does not imply equal selection priority. Specialized tools may create inputs, but they do not bypass final QA.

R is the primary workflow. Use Python only on explicit user request, to preserve an existing Python-native workflow, or when R has no suitable implementation; record the reason. An R failure must not silently switch a locked backend. Switching requires fresh preparation, authorization, and inspection. Python Matplotlib Figures, including Figures obtained from seaborn/Scanpy, can use `bf_render()` in the official `scripts/figure_style.py` helper to consume single-use authorization and export PNG/PDF/SVG with an official receipt. The [calling and review steps](../biofigure/references/python-rendering.md) retain the same preparation, CP2, real-font, text, size, source-hash, and actual-inspection gates. Initial support rejects rectangular heatmaps requiring dedicated cell-geometry audits and MathText/TeX. Other Python/CLI exports are not automatically certified; a receipt does not automatically grant CP3/CP4 PASS. Prepare and record Python plotting dependencies separately, without inheriting execution or platform qualification from existing R cases.

The `portable` / `all-public` profiles in `install_public_dependencies.R` pin R 4.6.1 and the listed package versions; this is neither a universal version lock on every R entry point nor a Python version constraint. See the [README](../README.en.md#quick-start) for cold installation and configured-environment starts, and the [platform record](PLATFORM-VALIDATION.md) for actual cross-platform evidence.

`components/` defines marks, labels, legends, annotations, statistical layers, and genomic tracks. Components are composable objects rather than complete templates. Data, label, annotation, and legend regions are allocated in millimetres before layers are drawn.

## 7. First-render standard

The default is a real Arial or Helvetica file, a pure white canvas, one standalone figure, and no unrequested title. Readable heatmaps use physically calculated square cells and restrained borders; classification strips are normally no wider than 3 mm. Dot plots use a fine black outline, with area and colour assigned to different variables. Legends stay outside the evidence region. Palettes follow data type, midpoint, category count, colour-vision accessibility, and greyscale separation rather than a fixed house palette.

Comparisons with biological replicates export a statistics table containing analysis scale, omnibus test, prespecified contrasts, multiplicity adjustment, effect sizes, confidence intervals, and exact P/q values. Unknown pairing or repeated-measure structure blocks invented tests. Illustrator is limited to final object-level edits; reproducible colour, position, and spacing changes return to code.

## 8. Inspection, critics, and benchmark

CP0 resolves scientific intent; CP1 fixes the scientific contract; CP2 locks the design; CP3 opens the final PNG and records its hash, size, viewer, and defects; CP4 releases only after critics and QA pass. A later checkpoint cannot pass after an earlier gate fails.

The Scientific Critic covers semantics and statistics; Visual covers hierarchy, density, composition, and whitespace; Publication covers fonts, line weights, clipping, and export; Anti-AI rejects decorative headings, cards, and generic template language. ML, imaging, genome, and mechanism figures add specialist critics. Benchmarking evaluates the skill across tasks with a common rubric; it does not replace artifact inspection. `CODE EXECUTES`, `FIGURE PASSES`, user approval, and journal acceptance are separate claims.

A fixed-case pass binds only the recorded inputs, code, environment, and actual output. New data require a fresh scientific and statistical contract plus fresh gates; other platforms require dependency, font, device, and artifact checks. The full V2 benchmark remains incomplete. Gallery inclusion, installation checks, and selected tests do not establish full qualification or a general aesthetic score.

## 9. Directory map

| Path | Responsibility |
|---|---|
| `SKILL.md` / `manifest.yaml` | Entry point and routing |
| `static/core/` | Non-negotiable scientific and visual stance |
| `references/` | Domain, chart, layout, statistics, export, and source rules |
| `patterns/` / `atlas/` | Design grammar and evidence |
| `components/` | Composable visual components |
| `schemas/` | Structured contracts |
| `scripts/` | Routing, retrieval, validation, and R style helpers |
| `critics/` / `checkpoints/` | Rendered-artifact gates |
| `benchmark/` / `test-prompts.json` | Cross-task regression evaluation |
| `examples/gallery/` | Runnable simulated templates |

Back to [README](../README.md) · [中文手册](HANDBOOK.zh-CN.md)
