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

    readonly property string cliCommand: Qt.resolvedUrl("../code/opencode-status").toString().replace("file://", "")

    function statusColor(s) {
        switch (s) {
            case "working": return "#2ecc71"
            case "blocked": return "#e74c3c"
            case "done": return "#3498db"
            default: return "#95a5a6"
        }
    }

    // Initial snapshot (one-shot), then --watch blocks on inotify until the
    // state file changes; onNewData re-arms the watch -> event-driven, no polling.
    function refresh() {
        if (loading || watching) {
            return
        }
        loading = true
        cli.connectSource(cliCommand)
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

    Timer {
        id: rearmTimer
        interval: 500
        repeat: false
        onTriggered: root.watch()
    }

    Component.onCompleted: refresh()

    compactRepresentation: CompactRepresentation { }
    fullRepresentation: FullRepresentation { }
}
