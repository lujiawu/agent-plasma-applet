import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    property bool loading: false
    property bool watching: false
    property bool dataAvailable: false
    property string errorMessage: ""
    property string errorType: ""
    property var agents: []
    property var counts: ({})
    property int totalCount: 0
    property bool tideLoading: false
    property bool tideAvailable: false
    property string tideErrorMessage: ""
    property string tidePhase: "UNKNOWN"
    property string tideMessage: ""
    property string tideNextBoundary: ""
    property var tideTodos: ({})
    property var tideWarnings: []

    readonly property string cliCommand: Qt.resolvedUrl("../code/opencode-status").toString().replace("file://", "")
    // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
    // readonly property string tokenCliCommand: Qt.resolvedUrl("../code/opencode-tokens").toString().replace("file://", "")
    readonly property string usageCliCommand: Qt.resolvedUrl("../code/opencode-usage").toString().replace("file://", "")
    readonly property string tideCliCommand: Qt.resolvedUrl("../code/ai-tide-status").toString().replace("file://", "")

    // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
    // property bool tokenLoading: false
    // property string tokenErrorType: ""
    // property string tokenErrorMessage: ""
    // property var tokens: []
    // property real tokenWeekCny: 0
    // property real tokenDeepseekBalance: 0

    property bool usageLoading: false
    property string usageErrorType: ""
    property string usageErrorMessage: ""
    property bool ocOk: false
    property real ocWeekPercent: 0
    property string ocWeekStatus: ""
    property real ocMonthPercent: 0
    property string ocMonthStatus: ""
    property bool xmkjOk: false
    property real xmkjRemainingCny: 0
    property real xmkjBudgetCny: 0
    property real xmkjWeekCny: 0
    property real xmkjMonthCny: 0
    property string xmkjStatus: ""
    property bool qwenOk: false
    property real qwenTotal: 0
    property int qwenUsed: 0
    property real qwenUsedPct: 0
    property string qwenResetDate: ""

    function statusColor(s) {
        switch (s) {
            case "working": return "#2ecc71"
            case "blocked": return "#e74c3c"
            case "done": return "#3498db"
            default: return "#95a5a6"
        }
    }

    function tideColor() {
        switch (tidePhase) {
            case "FOCUS": return "#2ecc71"
            case "MORNING":
            case "WIND_DOWN": return "#f39c12"
            case "SHUTDOWN_DUE": return "#e74c3c"
            case "OFF": return "#95a5a6"
            default: return "#e74c3c"
        }
    }

    function tidePhaseText() {
        switch (tidePhase) {
            case "MORNING": return "晨间"
            case "FOCUS": return "专注"
            case "WIND_DOWN": return "收尾"
            case "SHUTDOWN_DUE": return "该交接"
            case "OFF": return "已下班"
            default: return "异常"
        }
    }

    function formatTokens(n) {
        if (n >= 1e9) return (n / 1e9).toFixed(1) + "B"
        if (n >= 1e6) return (n / 1e6).toFixed(1) + "M"
        if (n >= 1e3) return (n / 1e3).toFixed(1) + "K"
        return String(n)
    }

    // Initial snapshot (one-shot), then --watch subscribes to herdr events until
    // an agent status changes; onNewData re-arms the watch -> event-driven, no polling.
    function refresh() {
        if (loading || watching) {
            return
        }
        loading = true
        cli.connectSource(cliCommand)
        refreshTide()
    }

    function refreshTide() {
        if (!tideLoading) {
            tideLoading = true
            tideCli.connectSource(tideCliCommand)
        }
    }

    function watch() {
        if (loading || watching) {
            return
        }
        watching = true
        cli.connectSource(cliCommand + " --watch")
    }

    Plasma5Support.DataSource {
        id: cli
        engine: "executable"
        connectedSources: []
        // ponytail: Plasma 6 has no Process QML type; the executable engine is the
        // only native runner and takes a shell command STRING. Safe here because
        // cliCommand is a fixed resolved path to our own CLI and the CLI self-resolves
        // the state file — no untrusted data enters the command.
        onNewData: function (sourceName, data) {
            cli.disconnectSource(sourceName)
            root.loading = false
            root.watching = false
            const exitCode = data["exit code"]
            const out = (data["stdout"] || "").trim()
            if (exitCode !== 0 || out === "") {
                root.dataAvailable = false
                root.errorType = exitCode === 0 ? "empty_output" : "cli_error"
                root.errorMessage = exitCode === 0 ? "CLI produced no output" : "CLI exited with code " + exitCode
                root.agents = []
                root.totalCount = 0
            } else {
                try {
                    const json = JSON.parse(out)
                    if (!json.ok) {
                        root.dataAvailable = false
                        root.errorType = json.error || "unknown"
                        root.errorMessage = json.message || "Unknown error"
                        root.agents = []
                        root.totalCount = 0
                    } else {
                        const list = json.agents || []
                        root.agents = list
                        root.counts = json.counts || ({})
                        root.totalCount = json.count || 0
                        if (list.length === 0) {
                            root.dataAvailable = false
                            root.errorType = ""
                            root.errorMessage = ""
                        } else {
                            root.dataAvailable = true
                            root.errorType = ""
                            root.errorMessage = ""
                        }
                    }
                } catch (e) {
                    root.dataAvailable = false
                    root.errorType = "invalid_json"
                    root.errorMessage = "Failed to parse CLI output"
                    root.agents = []
                    root.totalCount = 0
                }
            }
            // Debounce re-arm: if --watch fails instantly (e.g. state file dir
            // gone) this gap keeps the retry from becoming a tight spawn loop.
            rearmTimer.start()
        }
    }

    Plasma5Support.DataSource {
        id: tideCli
        engine: "executable"
        connectedSources: []
        // The command path and all dws arguments are fixed inside ai-tide-status.
        onNewData: function (sourceName, data) {
            tideCli.disconnectSource(sourceName)
            root.tideLoading = false
            const out = (data["stdout"] || "").trim()
            if (data["exit code"] !== 0 || out === "") {
                root.tideAvailable = false
                root.tideErrorMessage = "无法读取 AI Tide 状态"
                return
            }
            try {
                const json = JSON.parse(out)
                if (!json.ok) {
                    root.tideAvailable = false
                    root.tideErrorMessage = json.message || "无法读取 AI Tide 状态"
                    return
                }
                root.tideAvailable = true
                root.tideErrorMessage = ""
                root.tidePhase = json.phase || "UNKNOWN"
                root.tideMessage = json.message || ""
                root.tideNextBoundary = json.next_boundary || ""
                root.tideTodos = json.todos || ({})
                root.tideWarnings = json.warnings || []
            } catch (e) {
                root.tideAvailable = false
                root.tideErrorMessage = "AI Tide 输出无效"
            }
        }
    }

    // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
    // Plasma5Support.DataSource {
    //     id: tokenCli
    //     engine: "executable"
    //     connectedSources: []
    //     onNewData: function (sourceName, data) {
    //         tokenCli.disconnectSource(sourceName)
    //         root.tokenLoading = false
    //         const exitCode = data["exit code"]
    //         const out = (data["stdout"] || "").trim()
    //         if (exitCode !== 0 || out === "") {
    //             root.tokenErrorType = exitCode === 0 ? "empty_output" : "cli_error"
    //             root.tokenErrorMessage = exitCode === 0 ? "token CLI produced no output" : "token CLI exited with code " + exitCode
    //             root.tokens = []
    //             root.tokenDeepseekBalance = 0
    //         } else {
    //             try {
    //                 const json = JSON.parse(out)
    //                 if (!json.ok) {
    //                     root.tokenErrorType = json.error || "unknown"
    //                     root.tokenErrorMessage = json.message || "Unknown error"
    //                     root.tokens = []
    //                     root.tokenDeepseekBalance = 0
    //                 } else {
    //                     root.tokens = json.tokens || []
    //                     root.tokenWeekCny = json.week_actual_cny_ds || 0
    //                     root.tokenDeepseekBalance = json.deepseek_balance || 0
    //                     root.tokenErrorType = ""
    //                     root.tokenErrorMessage = ""
    //                 }
    //             } catch (e) {
    //                 root.tokenErrorType = "invalid_json"
    //                 root.tokenErrorMessage = "Failed to parse token CLI output"
    //                 root.tokens = []
    //                 root.tokenDeepseekBalance = 0
    //             }
    //         }
    //     }
    // }

    // OpenCode plan + xmkj (NewAPI) usage: a separate data source, fetched only
    // when the full representation is expanded (no Timer, no inotify). One-shot
    // per expand. Each source is independent: one failing does not hide the other.
    Plasma5Support.DataSource {
        id: usageCli
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            usageCli.disconnectSource(sourceName)
            root.usageLoading = false
            root.qwenOk = false
            const exitCode = data["exit code"]
            const out = (data["stdout"] || "").trim()
            if (exitCode !== 0 || out === "") {
                root.usageErrorType = exitCode === 0 ? "empty_output" : "cli_error"
                root.usageErrorMessage = exitCode === 0 ? "usage CLI produced no output" : "usage CLI exited with code " + exitCode
                root.ocOk = false
                root.xmkjOk = false
            } else {
                try {
                    const json = JSON.parse(out)
                    if (!json.ok) {
                        root.usageErrorType = json.error || "unknown"
                        root.usageErrorMessage = json.message || "Unknown error"
                        root.ocOk = false
                        root.xmkjOk = false
                    } else {
                        // opencode 源已在 CLI 侧暂时禁用（2026-11-27）：输出无 opencode 字段，ocOk 自然为 false，OC 行自动隐藏。
                        const oc = json.opencode || {}
                        root.ocOk = !!oc.ok
                        root.ocWeekPercent = oc.weekly ? oc.weekly.usagePercent || 0 : 0
                        root.ocWeekStatus = oc.weekly ? oc.weekly.status || "" : ""
                        root.ocMonthPercent = oc.monthly ? oc.monthly.usagePercent || 0 : 0
                        root.ocMonthStatus = oc.monthly ? oc.monthly.status || "" : ""
                        const xk = json.xmkj || {}
                        root.xmkjOk = !!xk.ok
                        root.xmkjRemainingCny = xk.remaining_cny || 0
                        root.xmkjBudgetCny = xk.budget_limit_cny || 0
                        root.xmkjWeekCny = xk.week_cny || 0
                        root.xmkjMonthCny = xk.month_cny || 0
                        root.xmkjStatus = xk.status || ""
                        const qw = json.qwen || {}
                        root.qwenOk = !!qw.ok
                        root.qwenTotal = qw.total || 0
                        root.qwenUsed = qw.used || 0
                        root.qwenUsedPct = qw.used_pct || 0
                        root.qwenResetDate = qw.reset_date || ""
                        root.usageErrorType = ""
                        root.usageErrorMessage = ""
                    }
                } catch (e) {
                    root.usageErrorType = "invalid_json"
                    root.usageErrorMessage = "Failed to parse usage CLI output"
                    root.ocOk = false
                    root.xmkjOk = false
                }
            }
        }
    }

    Timer {
        id: rearmTimer
        interval: 500
        repeat: false
        onTriggered: root.watch()
    }

    Component.onCompleted: refresh()

    // Lazy fetch: connect usage CLI on expand, disconnect on collapse.
    onExpandedChanged: {
        if (root.expanded) {
            // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
            // root.tokenLoading = true
            // tokenCli.connectSource(tokenCliCommand)
            root.usageLoading = true
            usageCli.connectSource(usageCliCommand)
            root.refreshTide()
        } else {
            // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
            // tokenCli.disconnectSource(tokenCliCommand)
            usageCli.disconnectSource(usageCliCommand)
            tideCli.disconnectSource(tideCliCommand)
            root.tideLoading = false
        }
    }

    compactRepresentation: CompactRepresentation { }
    fullRepresentation: FullRepresentation { }
}
