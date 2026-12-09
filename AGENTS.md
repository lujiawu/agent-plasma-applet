# AGENTS.md

KDE Plasma 6 Applet 改造工程：把空壳 `org.kde.plasma.systemmonitor.agents`
变为 **Agent Status** Plasmoid（只读展示 herdr 各 agent 的当前状态）。

## 当前真实状态（务必先核对）

- 工程源码位于 `~/scripts/org.kde.plasma.systemmonitor.agents/`（已迁出 Plasma
  安装树，避免 kpackagetool6 原地安装吞目录）。最初是 git 工程（`943bd64 feat: init`），
  仅含 `metadata.json`（KDE 自带 **Network Speed** 监控残留，`Id: org.kde.plasma.systemmonitor.net`）
  + `contents/config/faceproperties`（ksysguard 网络传感器），现已改造为 Agent Status。
- 包源在源码根的 `package/` 子目录，安装目标为 `~/.local/share/plasma/plasmoids/<id>`。
  **源目录（~/scripts）≠ 目标目录（系统 plasmoids）**，这是关键约束（见下）。

## 目标架构

```
QML (main/Compact/Full)
  ├─ opencode-status → herdr socket API（快照 + --watch 事件驱动，agent 状态）
  ├─ ai-tide-status  → dws todo + AI Tide 阶段（今日待办）
  └─ mix-token-usage → /home/lujiawu/.local/bin/mix-token-usage snapshot（独立 daemon：xmkj + opencode-go）
```

- `package/metadata.json`：Id 保持 `org.kde.plasma.systemmonitor.agents`，`X-Plasma-API-Minimum-Version: 6.0`，
  显示名 **Agent Status**。
- `package/contents/code/opencode-status`：Python 标准库 CLI，只读
  **herdr socket API**（`HERDR_SOCKET_PATH`，默认 `~/.config/herdr/herdr.sock`），输出 schema_version=2 协议。
  默认单次快照（`session.snapshot`）；`--watch` 用 `events.subscribe` 订阅
  `pane.agent_status_changed` + `pane.created`/`pane.closed`，收到事件后输出一次并退出。
- 底部"用量"数据源改为外部 CLI `/home/lujiawu/.local/bin/mix-token-usage snapshot`（独立 daemon，
  契约见 `~/github/mix-token-usage/docs/ui-integration.md`）。stdout 始终一行 JSON，exit code 仅诊断；
  每个源独立失败（一源挂只藏自己那行）。原 `opencode-usage` CLI 与 `qwen` 行已删除。
- `package/contents/ui/main.qml` + `CompactRepresentation.qml` + `FullRepresentation.qml`：
  Plasma 6 `PlasmoidItem`，用 `Plasma5Support.DataSource`（`engine: "executable"`）
  调 CLI。首次 `refresh()`（快照）→ `--watch` 阻塞等变化 → `onNewData` 后 500ms 重连，
  **事件驱动，无定时轮询**。Plasma 6 没有 `Process` QML 类型，`executable` 引擎是唯一
  原生跑外部命令的途径。
- `docs/herdr-state.md`：已探明的 herdr agent 字段（`status/folder/workspace/title`）
  与只读约定。

## 铁律（违反即返工）

- **QML 绝不直接读文件/SQLite**。数据流严格 `QML → CLI → herdr socket API`。
- CLI 只读 **herdr 状态**：绝不写/删任何 herdr 文件或 socket。`opencode-tokens` 可写**自身**派生数据（如 `~/.config/ds-balance.log`），不在此限。
- QML 调 CLI 走 `executable` 引擎，命令是**固定的 CLI 解析路径**（`cliCommand`），
  CLI 自解析 socket 路径，命令串里**不含任何不可信输入**。

## 本机环境约束（踩坑记录）

- `plasmoidviewer` 未安装，`pytest` 未安装。验证 CLI 用
  `python3 package/contents/code/opencode-status --pretty` 直连真实 herdr socket。
- **测试**：`tests/test_*.py` 是纯标准库脚本，直接 `python3 tests/test_*.py` 运行（无需 pytest）；
  token 数据源的契约测试归 `mix-token-usage` 项目，本仓库不再有 usage CLI 测试。
- **外部命令必须绝对路径默认**：plasmashell 由 systemd user service 拉起，其 `PATH` 不含
  `~/.npm-global/bin`。CLI 里 `shutil.which` 会静默找不到 `dws`，表现为对应行整行消失（无报错）。
  统一用 `os.environ.get(X, "/home/lujiawu/.npm-global/bin/...")` + 存在性检查 + PATH 回退。
  token 数据源本身已是绝对路径，不走 PATH。
- **生效方式**：QML 无热重载——改 QML 后 `bash scripts/install.sh`，再
  `systemctl --user restart plasma-plasmashell.service`（或面板移除重加 applet）。
  只改 CLI 脚本也必须先 `bash scripts/install.sh` 更新安装副本；若已有
  `opencode-status --watch` 子进程在跑，`watching=true` 会挡住 `refresh()`，收起再展开
  不会重连——杀掉该 watch 进程或重启 plasmashell 才会加载新 CLI。
- **字体**：`FullRepresentation.qml` 只有两个字号旋钮 `fontBase`（正文）/`fontCore`（用量核心数字）。
  QML 的 font 不从 Layout 继承，新增 `PlasmaComponents.Label` 必须显式写
  `font.pointSize: full.fontBase`，否则回落系统默认小字。
- **禁止原地安装**：`kpackagetool6 --install` 的源路径**不能**是
  `~/.local/share/plasma/plasmoids/<id>` 本身——它既是源又是目标，工具会移动/吞掉
  源目录并锁死 shell cwd（`NotFound: FileSystem.access`）。必须用 `package/` 子目录
  作源。正确更新命令（绝对路径，无需 `cd /tmp`）：
  `bash /home/lujiawu/scripts/org.kde.plasma.systemmonitor.agents/scripts/install.sh`
  （`install.sh` 用 `BASH_SOURCE` 解析路径，从不 `cd` 进源/目标目录，故 `cd /tmp`
  多余且会破坏相对路径）。仅当 cwd 已锁死时，先在新 shell `cd /tmp` 解锁。
- herdr socket：发现所有运行中的 session（`~/.config/herdr/herdr.sock` +
  `~/.config/herdr/sessions/*/herdr.sock`），`HERDR_SOCKET_PATH` 可覆盖（`:` 分隔多个）。
  CLI 合并各 session 的 agent，每条带 `session` 名；单源失败跳过，全部失败才报错。
  每个 RPC 请求用**新连接**（一次性请求-响应）；`events.subscribe` 例外——返回
  `subscription_started` 后保持连接，事件实时推送（有 `id` 是响应，有 `event` 是事件）。
- agent 字段映射（herdr snapshot → CLI 输出）：`status` ← `agent_status`、
  `folder` ← `cwd`、`workspace` ← workspace `label`、`title` ← `terminal_title_stripped`
  （去掉 `OC | ` 前缀）。

## 需求来源

完整改造规范（字段候选、错误类型、退出码、刷新规则）见仓库根的 `spec.md`。
若 `spec.md` 不在，向用户索取，不要凭记忆补细节。

## Agent skills

### Issue tracker

Issues 以本地 markdown 文件存于 `.scratch/<feature>/`。See `docs/agents/issue-tracker.md`.

### Triage labels

默认五角色标签（needs-triage / needs-info / ready-for-agent / ready-for-human / wontfix）。See `docs/agents/triage-labels.md`.

### Domain docs

单上下文布局：根 `CONTEXT.md` + `docs/adr/`。See `docs/agents/domain.md`.
