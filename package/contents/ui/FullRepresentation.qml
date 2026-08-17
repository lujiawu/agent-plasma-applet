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
            text: "Agent Status"
            font.bold: true
        }
        Item { Layout.fillWidth: true }
        PlasmaComponents.Button {
            text: root.loading ? "…" : "Refresh"
            enabled: !root.loading && !root.watching
            onClicked: root.refresh()
        }
    }

    PlasmaComponents.Label {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        text: "working " + (root.counts.working || 0) + " · blocked " + (root.counts.blocked || 0) + " · done " + (root.counts.done || 0)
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
            text: "无正在运行的 agent"
            color: Kirigami.Theme.disabledTextColor
            wrapMode: Text.Wrap
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        model: root.agents
        clip: true
        spacing: Kirigami.Units.smallSpacing
        delegate: RowLayout {
            width: ListView.view.width
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                width: Kirigami.Units.smallSpacing
                height: width
                radius: width / 2
                color: root.statusColor(modelData.status)
                Layout.alignment: Qt.AlignVCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents.Label {
                    text: modelData.title || modelData.folder || "(untitled)"
                    elide: Text.ElideRight
                    font.bold: true
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    text: [modelData.status, modelData.folder, modelData.workspace]
                          .filter(function(p) { return p; }).join(" · ")
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize - 1
                    Layout.fillWidth: true
                }
            }
        }
    }

    Kirigami.Separator {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === ""
        Layout.topMargin: Kirigami.Units.smallSpacing
    }

    // Token usage is secondary information, kept below the primary agent list.
    ColumnLayout {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === ""
        PlasmaComponents.Label {
            text: "Token 用量"
            color: Kirigami.Theme.disabledTextColor
            font.bold: true
            Layout.fillWidth: true
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: root.tokenLoading
            text: "读取 token 用量…"
            color: Kirigami.Theme.disabledTextColor
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.tokenLoading && root.tokenErrorType !== ""
            text: root.tokenErrorType === "usage_not_found" ? "无 opencode 用量数据" : (root.tokenErrorMessage || root.tokenErrorType)
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.Wrap
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.tokenLoading && root.tokenErrorType === "" && root.tokens.length === 0
            text: "本周无 token 用量"
            color: Kirigami.Theme.disabledTextColor
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: !root.tokenLoading && root.tokenErrorType === "" && root.tokens.length > 0
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: root.tokens
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    PlasmaComponents.Label {
                        text: modelData.provider
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    PlasmaComponents.Label {
                        text: "今 " + root.formatTokens(modelData.today_token)
                        horizontalAlignment: Text.AlignRight
                        color: Kirigami.Theme.disabledTextColor
                    }
                    PlasmaComponents.Label {
                        text: "周 " + root.formatTokens(modelData.week_token)
                        horizontalAlignment: Text.AlignRight
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.tokenLoading && root.tokenErrorType === "" && (root.tokens.length > 0 || root.tokenWeekCny > 0)
            text: "DeepSeek 实际周费 ¥" + root.tokenWeekCny.toFixed(2)
            color: Kirigami.Theme.textColor
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.tokenLoading && root.tokenErrorType === "" && root.tokenDeepseekBalance > 0
            text: "DeepSeek 剩余额度 ¥" + root.tokenDeepseekBalance.toFixed(2)
            color: Kirigami.Theme.disabledTextColor
        }
    }
}
