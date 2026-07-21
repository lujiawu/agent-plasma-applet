# AGENTS.md

KDE Plasma 6 Applet 改造工程：把空壳 `org.kde.plasma.systemmonitor.agents`
变为 **OpenCode Status** Plasmoid（只读展示最近更新的 OpenCode session）。

## 当前真实状态（务必先核对）

- 工程源码位于 `~/scripts/org.kde.plasma.systemmonitor.agents/`（已迁出 Plasma
  安装树，避免 kpackagetool6 原地安装吞目录）。最初是 git 工程（`943bd64 feat: init`），
  仅含 `metadata.json`（KDE 自带 **Network Speed** 监控残留，`Id: org.kde.plasma.systemmonitor.net`）
  + `contents/config/faceproperties`（ksysguard 网络传感器），现已改造为 OpenCode Status。
- 包源在源码根的 `package/` 子目录，安装目标为 `~/.local/share/plasma/plasmoids/<id>`。
  **源目录（~/scripts）≠ 目标目录（系统 plasmoids）**，这是关键约束（见下）。

## 目标架构

```
QML (main/Compact/Full)  →  CLI: package/contents/code/opencode-status  →  OpenCode SQLite
```

- `package/metadata.json`：Id 保持 `org.kde.plasma.systemmonitor.agents`，`X-Plasma-API-Minimum-Version: 6.0`。
- `package/contents/code/opencode-status`：Python 标准库 CLI，输出 spec §7.3 JSON 协议。
- `package/contents/ui/main.qml` + `CompactRepresentation.qml` + `FullRepresentation.qml`：
  Plasma 6 `PlasmoidItem`，用 `Plasma5Support.DataSource`（`engine: "executable"`）
  调 CLI，处理 loading/success/empty/error 四态。Plasma 6 **没有** `Process` QML
  类型，`executable` 引擎是唯一原生跑外部命令的途径。
- `docs/sqlite-schema.md`：已探明的 session 表字段与只读连接约定。

## 铁律（违反即返工）

- **QML 绝不直接读 SQLite**。数据流严格 `QML → CLI → SQLite`（spec §15.1）。
- CLI 只读：`...?mode=ro` + `PRAGMA query_only=ON; busy_timeout=2000`。
- **绝不复制用户数据库文件**作为读取方案（OpenCode 用 WAL，复制单文件丢最新数据）；
  不得设 `immutable=1`（spec §8.2）。
- 不改数据库、不迁移、不写任何 DDL/DML。
- QML 调 CLI 走 `executable` 引擎，命令是**固定的 CLI 解析路径**（`cliCommand`），
  CLI 自解析 DB 路径，命令串里**不含任何不可信输入**——以此满足 spec §9.2 的防注入
  意图（Plasma 6 无 `Process`，无法用参数数组）。

## 本机环境约束（踩坑记录）

- `plasmoidviewer` 未安装，`pytest` 未安装。验证 CLI 用
  `python3 package/contents/code/opencode-status --pretty` 直连真实库。
- **禁止原地安装**：`kpackagetool6 --install` 的源路径**不能**是
  `~/.local/share/plasma/plasmoids/<id>` 本身——它既是源又是目标，工具会移动/吞掉
  源目录并锁死 shell cwd（`NotFound: FileSystem.access`）。必须用 `package/` 子目录
  作源。若 cwd 已锁死，先在新 shell `cd /tmp` 解锁。
- 真实库：`~/.local/share/opencode/opencode.db`（活跃 WAL，~751MB，309 session）。
  `session` 表字段：`id, title, directory, project_id, model(JSON), agent,
  time_updated(INTEGER 毫秒)`。

## 需求来源

完整改造规范（字段候选、错误类型、退出码、刷新规则）见仓库根的 `spec.md`。
若 `spec.md` 不在，向用户索取，不要凭记忆补细节。
