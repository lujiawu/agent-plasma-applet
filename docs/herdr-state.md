# agent-status.json 只读格式约定

`herdr-bridge` daemon（systemd user 服务）原子写入的 agent 状态文件，本 applet 的
唯一数据源。路径：`~/.cache/agent-status.json`（可用 `$HERDR_STATE_FILE` 覆盖，
CLI 通过 `--state-file` 传入）。

## 字段

顶层是 JSON **数组**，每项一个 agent（pane）：

| 字段        | 类型   | 说明                                                     |
| ----------- | ------ | -------------------------------------------------------- |
| `status`    | string | `working \| blocked \| done \| idle \| unknown`          |
| `folder`    | string | agent cwd 的 basename，可能为空                          |
| `workspace` | string | herdr workspace id，可能为空                             |
| `title`     | string | 终端标题，可能为空                                       |

示例：

```json
[{"status":"working","folder":"c-iot-server","workspace":"w1E","title":"✅ c-iot-server"}]
```

注意：herdr 可能写入 `folder/workspace/title` 全空的占位项（agent 已检测到但尚无
上下文），CLI 原样透传，不过滤、不丢弃。

## 写入方式

`atomic_write`（mkstemp + `os.replace`）保证读者永远看到完整内容，不会读到半截。
因此**监听父目录**（inotify `MOVED_TO/CLOSE_WRITE/CREATE/DELETE`）而非文件 inode
——原子替换会让文件 inode 失效。

## 只读约定（铁律）

- CLI 只读，绝不写/删该文件，也不创建任何文件。此铁律仅覆盖 herdr state；token CLI 自身维护的派生数据（ds-balance.log）不在此限。
- `status` 之外的字段（herdr 内部结构）对 applet 透明，不解析。
- 未知 `status` 值一律归为 `unknown`。
