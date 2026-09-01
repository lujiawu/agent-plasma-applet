# herdr socket API 只读约定

`opencode-status` CLI 的唯一数据源是 **herdr socket API**（`HERDR_SOCKET_PATH`，
默认 `~/.config/herdr/herdr.sock`）。CLI 只读，绝不写/删任何 herdr 文件或 socket。

## 数据获取

- **快照**：`session.snapshot`（JSON-RPC over Unix socket，一次性请求-响应）。
- **事件订阅**：`events.subscribe` 订阅 `pane.agent_status_changed` +
  `pane.created`/`pane.closed`。返回 `subscription_started` 后保持连接，事件实时推送
  （有 `id` 是响应，有 `event` 是事件推送）。

## 字段映射（herdr snapshot → CLI 输出）

| CLI 输出 | herdr snapshot 字段 | 说明 |
| -------- | ------------------- | ---- |
| `status` | `agent_status`      | `working \| blocked \| done \| idle \| unknown` |
| `folder` | `cwd`               | agent 工作目录 |
| `workspace` | workspace `label` | 从 `snapshot.workspaces` 按 `workspace_id` 映射 |
| `title`  | `terminal_title_stripped` | 去掉 `OC | ` 前缀 |

## 只读约定（铁律）

- CLI 只读，绝不写/删任何 herdr 文件或 socket。此铁律仅覆盖 herdr 状态；token CLI 自身维护的派生数据（ds-balance.log）不在此限。
- `status` 之外的字段（herdr 内部结构）对 applet 透明，不解析。
- 未知 `status` 值一律归为 `unknown`。
- 无 `agent` 字段的 pane（纯 shell）不输出。