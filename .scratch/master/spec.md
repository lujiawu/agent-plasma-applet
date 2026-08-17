# Agent Status Plasmoid — Token 用量展示

Compact spec synthesised from the grill-with-docs session (next-phase enhancement
on top of the frozen MVP in `spec.md`). Contains only confirmed decisions.

## Problem

MVP 冻结后，plasmoid 仅只读展示 herdr agent 状态，缺少 LLM token 用量可视化。用户展开
面板时希望看到各 provider 的今日/本周 token 与 DeepSeek 实际周费，而不必切到终端跑
`llm-usage`。

## Solution

新增独立、stdlib-only 的 CLI `package/contents/code/opencode-tokens`（参考
`~/.config/bin/llm-usage` 重写聚合逻辑，不 shell out），输出复用 `opencode-status` 的
envelope 协议（`schema_version` / `ok` / `error`）。QML 用第二个 `executable` DataSource，
在 FullRepresentation 展开时（`onExpandedChanged`）按需读取，无 Timer、无 inotify。
FullRepresentation 新增「Token 用量」分区（per-provider 今/周 + DeepSeek 实际周费 ¥）。

## Decisions

- 独立 CLI，不扩展 `opencode-status`（数据源正交：agent-status.json vs opencode.db/ds-balance.log）。
- 不 shell out 到 `llm-usage`：其模块顶层 `import tabulate`，缺包即 `exit 1`（即便 `--json`）；
  stdlib-only 是项目铁律（spec §3）。
- 刷新模型：展开即读，不轮询。token 是慢变时间窗口量，用户交互驱动最懒且正确。
- 展示粒度：per-provider 今日/本周 token + DeepSeek 实际 CNY；Compact 不变。
- 协议：复用 envelope，QML `onNewData` 错误分支可共用。
- 错误：`usage_not_found`（无数据源）/ `ds-balance.log` 缺失→`week_actual_cny_ds:0` /
  空聚合透传空数组（对齐 agent-status）。
- 领域术语 `token`/`provider`/`week_actual_cny_ds` 写入 `CONTEXT.md`。

## Acceptance and testing

- `opencode-tokens` 输出合法 envelope JSON；week 聚合与 `llm-usage --group provider --json` 一致。
- 无 opencode 数据源时 `ok:false, error:"usage_not_found"`。
- QML 展开时拉取、折叠时断开；token 分区正确渲染 per-provider 行与 CNY 行。
- 集成测试按用户要求跳过（spec §11 的 pytest 约束不在本环境执行）。

## Out of scope

- Timer 轮询、inotify 监听 token 源。
- Compact 加 token 概要（后续）。
- per-model 维度、USD 预估费、汇率换算。
- 点击 agent 聚焦终端等交互增强。
