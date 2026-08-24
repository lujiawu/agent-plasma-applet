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
QML (main/Compact/Full)  →  CLI: package/contents/code/opencode-status  →  ~/.cache/agent-status.json
```

- `package/metadata.json`：Id 保持 `org.kde.plasma.systemmonitor.agents`，`X-Plasma-API-Minimum-Version: 6.0`，
  显示名 **Agent Status**。
- `package/contents/code/opencode-status`：Python 标准库 CLI，只读
  `agent-status.json`（herdr-bridge 原子写入的 JSON 数组），输出 schema_version=2 协议。
  默认单次快照；`--watch` 用 inotify 监听**父目录**（原子替换安全），变化后输出一次并退出。
- `package/contents/ui/main.qml` + `CompactRepresentation.qml` + `FullRepresentation.qml`：
  Plasma 6 `PlasmoidItem`，用 `Plasma5Support.DataSource`（`engine: "executable"`）
  调 CLI。首次 `refresh()`（快照）→ `--watch` 阻塞等变化 → `onNewData` 后 500ms 重连，
  **事件驱动，无定时轮询**。Plasma 6 没有 `Process` QML 类型，`executable` 引擎是唯一
  原生跑外部命令的途径。
- `docs/herdr-state.md`：已探明的 herdr state 字段（`status/folder/workspace/title`）
  与只读约定。

## 铁律（违反即返工）

- **QML 绝不直接读文件/SQLite**。数据流严格 `QML → CLI → agent-status.json`。
- CLI 只读 **herdr state**：绝不写/删 `~/.cache/agent-status.json`（herdr-bridge 拥有的状态文件）。`opencode-tokens` 可写**自身**派生数据（如 `~/.config/ds-balance.log`），不在此限。
- QML 调 CLI 走 `executable` 引擎，命令是**固定的 CLI 解析路径**（`cliCommand`），
  CLI 自解析 state 路径，命令串里**不含任何不可信输入**。

## 本机环境约束（踩坑记录）

- `plasmoidviewer` 未安装，`pytest` 未安装。验证 CLI 用
  `python3 package/contents/code/opencode-status --pretty` 直连真实 state 文件。
- **禁止原地安装**：`kpackagetool6 --install` 的源路径**不能**是
  `~/.local/share/plasma/plasmoids/<id>` 本身——它既是源又是目标，工具会移动/吞掉
  源目录并锁死 shell cwd（`NotFound: FileSystem.access`）。必须用 `package/` 子目录
  作源。正确更新命令（绝对路径，无需 `cd /tmp`）：
  `bash /home/lujiawu/scripts/org.kde.plasma.systemmonitor.agents/scripts/install.sh`
  （`install.sh` 用 `BASH_SOURCE` 解析路径，从不 `cd` 进源/目标目录，故 `cd /tmp`
  多余且会破坏相对路径）。仅当 cwd 已锁死时，先在新 shell `cd /tmp` 解锁。
- 真实 state：`~/.cache/agent-status.json`（herdr-bridge 原子写入，字段
  `status ∈ working|blocked|done|idle|unknown`、`folder`、`workspace`、`title`）。
- **inotify 监听父目录而非文件**：herdr-bridge 用 `os.replace` 原子替换，监听文件
  inode 在替换后失效；监听父目录可捕获 `MOVED_TO/CLOSE_WRITE/CREATE/DELETE`。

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
