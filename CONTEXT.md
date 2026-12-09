# Agent Status Plasmoid

只读展示 herdr 各 agent 当前状态的 KDE Plasma 6 applet。数据流 `QML → CLI → herdr socket API`，CLI 是唯一允许触碰 herdr 状态的组件。

## Language

**Agent**:
herdr 中的一个 pane/终端会话，applet 展示其当前状态。
_Avoid_: process, session

**Workspace**:
herdr 工作区 id，可能为空。
_Avoid_: project

**Folder**:
agent 工作目录的 basename，可能为空。
_Avoid_: directory, path

**Status**:
agent 当前状态，∈ `working | blocked | done | idle | unknown`。
_Avoid_: state

**State file**:
`~/.cache/agent-status.json`，herdr-bridge 原子写入的旧数据源（已废弃，CLI 现直连 herdr socket）。
_Avoid_: cache

**herdr socket API**:
CLI 唯一数据源。发现所有运行中的 session socket（`~/.config/herdr/herdr.sock` + `~/.config/herdr/sessions/*/herdr.sock`），`HERDR_SOCKET_PATH` 可覆盖。`session.snapshot` 取快照，`events.subscribe` 订阅 `pane.agent_status_changed` 事件；各 session 的 agent 合并输出，每条带 `session` 名。
_Avoid_: bridge

**Token**:
大模型用量（input + output + cache 全计），时间窗口量（今日 / 本周）。
_Avoid_: cost

**Provider**:
消息来源 id（`opencode` / `xmkj-dev` / `alibaba-token-plan-cn` / `deepseek` / ...）。
_Avoid_: model

**week_actual_cny_ds**:
DeepSeek 实际周费（CNY），由 `ds-balance.log` 自然周窗口逐日求和得到。
_Avoid_: cost

**ds-balance.log**:
token CLI 自身维护的派生数据文件（默认 `~/.config/ds-balance.log`），记录 DeepSeek 每日起始/当前余额，自然周逐日求和得实际周费。
_Avoid_: state file

**OpenCode usage**:
opencode-go 订阅用量，由 `mix-token-usage` daemon 调官方 `/inference/go/v1/usage` 提供，含 `weekly` / `monthly` 的 `usagePercent` / `resetsAt` / `status`。本 applet 仅展示 `weekly` / `monthly` 的 `usagePercent`。
_Avoid_: token

**xmkj usage**:
NewAPI 网关的用户用量：剩余额度（CNY）、预算、周/月消耗，由 `mix-token-usage` daemon 提供。本 applet 展示剩余额度与本月消耗。
_Avoid_: token, quota

**mix-token-usage**:
独立的 token 用量 daemon，契约见 `~/github/mix-token-usage/docs/ui-integration.md`；本 applet 通过绝对路径 `/home/lujiawu/.local/bin/mix-token-usage snapshot` 取一行 JSON 快照。
_Avoid_: bb-browser, CLI
