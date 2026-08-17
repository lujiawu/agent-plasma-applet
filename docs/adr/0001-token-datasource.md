# Token 展示走独立 CLI + 展开即读，不轮询

MVP 冻结后新增 token 用量展示。决定：`opencode-tokens` 为独立、stdlib-only 的 CLI（参考
`~/.config/bin/llm-usage` 自行重写聚合逻辑，不 shell out）；输出复用 `opencode-status` 的
envelope 协议（`schema_version` / `ok` / `error`）；数据在 FullRepresentation 展开时按需读取，
无 Timer、无 inotify。token CLI 内联 ds-balance 的 DeepSeek 余额抓取并维护自身
`ds-balance.log`（写自身派生数据，不违反铁律——铁律仅约束 herdr 的 `agent-status.json`）。

**Considered Options**
- 调 `llm-usage --json` 透传：代码最少，但 `llm-usage` 模块顶层 `import tabulate`，缺包即
  `exit 1`（即便 `--json` 路径），且耦合其安装路径与输出形状。
- Timer 轮询 token：与 §8 事件驱动铁律冲突，且 token 慢变无需轮询。
- inotify 监听：token 源是 `opencode.db` / `ds-balance.log` 实时计算值，无稳定可 watch 的文件。

**Consequences**
- `opencode-tokens` 与 `opencode-status` 正交：agent 状态仍走 inotify watch 链路，token 走
  第二个 `executable` DataSource，由 `Plasmoid.expandedChanged` 连接/断开。
- 错误协议对齐 agent-status：`usage_not_found`（db 缺失）、`week_actual_cny_ds: 0`（ds-balance
  缺失降级）、空聚合透传空数组。
