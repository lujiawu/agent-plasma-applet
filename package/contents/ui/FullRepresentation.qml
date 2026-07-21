import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: full
    anchors.fill: parent
    anchors.margins: Kirigami.Units.largeSpacing
    Layout.minimumWidth: Kirigami.Units.gridUnit * 18
    Layout.minimumHeight: Kirigami.Units.gridUnit * 12
    Layout.preferredWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredHeight: Kirigami.Units.gridUnit * 14
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        Kirigami.Icon {
            source: "applications-development"
            implicitWidth: Kirigami.Units.iconSizes.medium
            implicitHeight: Kirigami.Units.iconSizes.medium
        }
        PlasmaComponents.Label {
            text: "OpenCode Status"
            font.bold: true
        }
        Item { Layout.fillWidth: true }
        PlasmaComponents.Button {
            text: root.loading ? "…" : "Refresh"
            enabled: !root.loading
            onClicked: root.refresh()
        }
    }

    PlasmaComponents.Label {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        text: "活跃(30秒): " + root.activeCount + "  ·  近5分钟: " + root.recentCount
        color: Kirigami.Theme.disabledTextColor
    }

    PlasmaComponents.BusyIndicator {
        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
        Layout.fillWidth: true
        Layout.fillHeight: true
        running: root.loading
        visible: root.loading
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.loading && root.errorType !== ""
        PlasmaComponents.Label {
            text: "Error"
            color: Kirigami.Theme.negativeTextColor
            font.bold: true
        }
        PlasmaComponents.Label {
            text: root.errorMessage || root.errorType
            wrapMode: Text.Wrap
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.loading && root.errorType === "" && !root.dataAvailable
        PlasmaComponents.Label {
            text: "无活跃 / 近5分钟会话"
            color: Kirigami.Theme.disabledTextColor
            wrapMode: Text.Wrap
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        model: root.sessions
        clip: true
        spacing: Kirigami.Units.smallSpacing
        delegate: RowLayout {
            width: ListView.view.width
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                width: Kirigami.Units.smallSpacing
                height: width
                radius: width / 2
                color: modelData.active ? Kirigami.Theme.positiveTextColor
                                        : Kirigami.Theme.disabledTextColor
                Layout.alignment: Qt.AlignVCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents.Label {
                    text: modelData.title || "(untitled)"
                    elide: Text.ElideRight
                    font.bold: true
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    text: [modelData.project_label, modelData.model, modelData.updated_relative]
                          .filter(function(p) { return p; }).join(" · ")
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize - 1
                    Layout.fillWidth: true
                }
            }
        }
    }
}
