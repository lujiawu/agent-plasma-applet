import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    property bool loading: false
    property bool dataAvailable: false
    property string errorMessage: ""
    property string errorType: ""
    property var sessions: []
    property int activeCount: 0
    property int recentCount: 0

    readonly property int refreshInterval: 15000
    readonly property string cliCommand: Qt.resolvedUrl("../code/opencode-status").toString().replace("file://", "")

    function refresh() {
        if (loading) {
            return
        }
        loading = true
        errorMessage = ""
        errorType = ""
        cli.connectSource(cliCommand)
    }

    Plasma5Support.DataSource {
        id: cli
        engine: "executable"
        connectedSources: []
        // ponytail: Plasma 6 has no Process QML type; the executable engine is the
        // only native runner and takes a shell command STRING. Safe here because
        // cliCommand is a fixed resolved path to our own CLI and the CLI self-resolves
        // the DB (spec 5) — no untrusted data enters the command, so spec 9.2's
        // injection concern does not apply.
        onNewData: function (sourceName, data) {
            cli.disconnectSource(sourceName)
            loading = false
            activeCount = 0
            recentCount = 0
            const exitCode = data["exit code"]
            const out = (data["stdout"] || "").trim()
            if (exitCode !== 0 || out === "") {
                dataAvailable = false
                errorType = exitCode === 0 ? "empty_output" : "cli_error"
                errorMessage = exitCode === 0 ? "CLI produced no output" : "CLI exited with code " + exitCode
                sessions = []
                return
            }
            try {
                const json = JSON.parse(out)
                if (!json.ok) {
                    dataAvailable = false
                    errorType = json.error || "unknown"
                    errorMessage = json.message || "Unknown error"
                    sessions = []
                    return
                }
                const list = json.sessions || []
                if (list.length === 0) {
                    dataAvailable = false
                    errorType = ""
                    errorMessage = ""
                    sessions = []
                    return
                }
                dataAvailable = true
                errorType = ""
                errorMessage = ""
                sessions = list
                activeCount = json.active_count || 0
                recentCount = json.recent_count || 0
            } catch (e) {
                dataAvailable = false
                errorType = "invalid_json"
                errorMessage = "Failed to parse CLI output"
                sessions = []
            }
        }
    }

    Timer {
        interval: refreshInterval
        running: true
        repeat: true
        onTriggered: refresh()
    }

    Component.onCompleted: refresh()

    compactRepresentation: CompactRepresentation { }
    fullRepresentation: FullRepresentation { }
}
