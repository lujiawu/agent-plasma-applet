# Agent Status Plasmoid

只读展示 herdr 各 agent 当前状态的 KDE Plasma 6 applet。数据流 `QML → CLI → agent-status.json`，CLI 是唯一允许触碰 state file 的组件。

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
`~/.cache/agent-status.json`，herdr-bridge 原子写入、applet 唯一只读数据源。
_Avoid_: cache

**herdr-bridge**:
原子写入 state file 的 systemd user 守护进程。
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
opencode 订阅/计划用量，由 `bb-browser site opencode/usage` 提供，分 `rolling` / `weekly` / `monthly` 三窗口（各含 `usagePercent` / `resetsAt` / `status`）。本 applet 仅展示 `weekly` / `monthly` 的 `usagePercent`。
_Avoid_: token

**bb-browser**:
获取 OpenCode usage 的 CLI，固定路径 `~/.npm-global/bin/bb-browser`；由 `opencode-usage` 子进程调用。
_Avoid_: browser
