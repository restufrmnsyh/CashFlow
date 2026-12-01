# CashFlow implementation references

Rendered through FigCraft's native headless MCP exporter on 26 November 2026 from [CashFlow.figcraft](../CashFlow.figcraft). The editable native document remains the source of truth.

316 PNG files cover 158 native frames/component references in both Light and Dark. Of these, 90 distinct mobile frames are 390 × 844. The remaining exports are component families, sheets, dialogs and pickers at native dimensions. There are also 27 SVG icon references.

- [Main screens](main/): Beranda, Anggaran, Aktivitas and Akun, plus their overlay references.
- [Authentication](authentication/) and [onboarding](onboarding/).
- [Transactions](transactions/), [transfers](transfers/), [wallets](wallets/), [budgets](budgets/) and [categories](categories/).
- [Safe-to-Spend](safe-to-spend/), [synchronization](synchronization/) and [account](account/).
- [Pickers](pickers/), [prototype mirrors](prototype/), [components](components/) and [SVG icons](icons/).

Each feature has `light/` and `dark/` folders. Filenames begin with the native node ID. [manifest.json](manifest.json) provides source name, ID, theme, dimensions and path. [audit.json](audit.json) contains current structural/contrast/arithmetic results and full frame/component inventories.

These are editor-state renders. Native prototype entry actions may populate edit fields or change sample values; default editor values are not application initialization rules. For exercised scenario captures, retain [Phase 4 presenter evidence](../previews/phase-4/). Component-set exports can include set outlines and transparent backgrounds. SVG stroke/fill colors must be mapped to semantic theme roles when used in Flutter.

See [DESIGN_FREEZE](../../docs/DESIGN_FREEZE.md) for review scope and limitations, [DESIGN_TOKENS](../../docs/DESIGN_TOKENS.md) for actual tokens, and [NAVIGATION](../../docs/NAVIGATION.md) for production behavior. No Flutter application or cloud service is implemented by these images.
