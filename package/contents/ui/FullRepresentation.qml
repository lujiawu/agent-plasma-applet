import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: full
    anchors.fill: parent
    anchors.margins: Kirigami.Units.largeSpacing
    Layout.minimumWidth: Kirigami.Units.gridUnit * 20
    Layout.preferredWidth: Kirigami.Units.gridUnit * 26
    spacing: Kirigami.Units.smallSpacing

    // 字号唯一旋钮：正文=fontBase，次级=fontBase-1，徽标=fontBase-2，潮汐标题=fontBase+2。
    // QML 的 font 不从 Layout 继承，Label 必须逐个显式引用，否则回落系统默认字号。
    readonly property real fontBase: Kirigami.Theme.defaultFont.pointSize + 2
    // 用量行核心数字：比正文再大一级并加粗，形成主次对比。
    readonly property real fontCore: Kirigami.Theme.defaultFont.pointSize + 3

    function statusText(s) {
        switch (s) {
            case "working": return "进行中"
            case "blocked": return "阻塞"
            case "done": return "完成"
            default: return "未知"
        }
    }

    function agentBadge(a) {
        switch (a) {
            case "opencode": return "OC"
            case "hermes": return "H"
            default: return "?"
        }
    }

    function primaryConflict() {
        if ((root.counts.blocked || 0) > 0)
            return "有 " + root.counts.blocked + " 个 Agent 阻塞，留待下个检查点处理"
        return root.tideWarnings.length > 0 ? root.tideWarnings[0] : ""
    }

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
            font.pointSize: full.fontBase
        }
        Item { Layout.fillWidth: true }
        PlasmaComponents.Button {
            text: root.loading ? "…" : "Refresh"
            enabled: !root.loading && !root.watching
            onClicked: root.refresh()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: tideContent.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: Kirigami.Units.smallSpacing
        color: Kirigami.Theme.alternateBackgroundColor
        border.width: 1
        border.color: root.tideColor()

        Rectangle {
            width: 4
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: width / 2
            color: root.tideColor()
        }

        ColumnLayout {
            id: tideContent
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents.Label {
                    text: root.tideAvailable ? root.tidePhaseText() : "异常"
                    color: root.tideColor()
                    font.bold: true
                    font.pointSize: full.fontBase + 2
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Label {
                    visible: root.tideAvailable && root.tideNextBoundary !== ""
                    text: "下一边界 " + root.tideNextBoundary
                    color: Kirigami.Theme.disabledTextColor
                    font.pointSize: full.fontBase - 1
                }
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.tideAvailable ? root.tideMessage : root.tideErrorMessage
                wrapMode: Text.Wrap
                font.pointSize: full.fontBase
            }
            Kirigami.Separator { Layout.fillWidth: true }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                visible: root.tideAvailable && root.tideTodos.available
                text: (root.tideTodos.label || "今日待办") + "  " + (root.tideTodos.count || 0) + " 项"
                      + ((root.tideTodos.urgent_count || 0) > 0 ? " · 高优先级 " + root.tideTodos.urgent_count + " 项" : "")
                font.bold: true
                font.pointSize: full.fontBase
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                visible: root.tideAvailable && !root.tideTodos.available
                text: "今日待办不可用：" + (root.tideTodos.error || "未知错误")
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.Wrap
                font.pointSize: full.fontBase
            }
            Repeater {
                model: root.tideAvailable && root.tideTodos.available ? (root.tideTodos.items || []).slice(0, 3) : []
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: "• " + modelData.title
                    elide: Text.ElideRight
                    color: modelData.priority >= 30 ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                    font.pointSize: full.fontBase
                }
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                visible: root.tideAvailable && full.primaryConflict() !== ""
                text: "! " + full.primaryConflict()
                color: Kirigami.Theme.negativeTextColor
                font.bold: true
                wrapMode: Text.Wrap
                font.pointSize: full.fontBase
            }
        }
    }

    Kirigami.Separator { Layout.fillWidth: true }

    PlasmaComponents.Label {
        text: "Agents"
        font.bold: true
        color: Kirigami.Theme.disabledTextColor
        font.pointSize: full.fontBase
    }

    PlasmaComponents.Label {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        text: "进行中 " + (root.counts.working || 0) + " · 阻塞 " + (root.counts.blocked || 0) + " · 完成 " + (root.counts.done || 0)
        color: Kirigami.Theme.disabledTextColor
        font.pointSize: full.fontBase - 1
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
            font.pointSize: full.fontBase
        }
        PlasmaComponents.Label {
            text: root.errorMessage || root.errorType
            wrapMode: Text.Wrap
            font.pointSize: full.fontBase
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
            font.pointSize: full.fontBase
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(1, root.agents.length) * Kirigami.Units.gridUnit * 3
        visible: !root.loading && root.errorType === "" && root.dataAvailable
        model: root.agents
        clip: true
        spacing: Kirigami.Units.smallSpacing
        delegate: RowLayout {
            width: ListView.view.width
            spacing: Kirigami.Units.smallSpacing
            Rectangle {
                width: Kirigami.Units.gridUnit * 0.25
                height: width
                radius: width / 2
                color: root.statusColor(modelData.status)
                Layout.alignment: Qt.AlignVCenter
            }
            PlasmaComponents.Label {
                text: full.agentBadge(modelData.agent)
                font.bold: true
                font.pointSize: full.fontBase - 2
                color: modelData.agent === "opencode" ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.disabledTextColor
                Layout.alignment: Qt.AlignVCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents.Label {
                    text: modelData.title || modelData.folder_basename || "(untitled)"
                    elide: Text.ElideRight
                    font.bold: true
                    color: modelData.status === "working"
                          ? root.statusColor("working")
                          : (modelData.focused ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor)
                    font.pointSize: full.fontBase
                    Layout.fillWidth: true
                }
                PlasmaComponents.Label {
                    text: [full.statusText(modelData.status), modelData.workspace, modelData.folder_basename]
                          .filter(function(p) { return p; }).join(" · ")
                    color: modelData.status === "working"
                          ? root.statusColor("working")
                          : Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                    font.pointSize: full.fontBase - 1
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

    // ponytail: opencode-tokens 链路已移除（2026-09-01），原因：token 用量需求不再由 plasmoid 展示。
    // ColumnLayout {
    //     Layout.fillWidth: true
    //     visible: !root.loading && root.errorType === ""
    //     PlasmaComponents.Label { text: "Token 用量"; color: Kirigami.Theme.disabledTextColor; font.bold: true; Layout.fillWidth: true }
    //     PlasmaComponents.Label { Layout.fillWidth: true; visible: root.tokenLoading; text: "读取 token 用量…"; color: Kirigami.Theme.disabledTextColor }
    //     PlasmaComponents.Label { Layout.fillWidth: true; visible: !root.tokenLoading && root.tokenErrorType !== ""; text: root.tokenErrorType === "usage_not_found" ? "无 opencode 用量数据" : (root.tokenErrorMessage || root.tokenErrorType); color: Kirigami.Theme.negativeTextColor; wrapMode: Text.Wrap }
    //     PlasmaComponents.Label { Layout.fillWidth: true; visible: !root.tokenLoading && root.tokenErrorType === "" && root.tokens.length === 0; text: "本周无 token 用量"; color: Kirigami.Theme.disabledTextColor }
    //     ColumnLayout { Layout.fillWidth: true; visible: !root.tokenLoading && root.tokenErrorType === "" && root.tokens.length > 0; spacing: Kirigami.Units.smallSpacing; Repeater { model: root.tokens; delegate: RowLayout { Layout.fillWidth: true; spacing: Kirigami.Units.smallSpacing; PlasmaComponents.Label { text: modelData.provider; elide: Text.ElideRight; Layout.fillWidth: true } PlasmaComponents.Label { text: "今 " + root.formatTokens(modelData.today_token); horizontalAlignment: Text.AlignRight; color: Kirigami.Theme.disabledTextColor } PlasmaComponents.Label { text: "周 " + root.formatTokens(modelData.week_token); horizontalAlignment: Text.AlignRight; color: Kirigami.Theme.disabledTextColor } } } }
    // }

    // Usage: xmkj (NewAPI) quota + qwen (qianwen) credits, fetched on expand only.
    // One row per provider; each source is independent (one failing hides only itself).
    // ponytail: OC plan 行暂时禁用（2026-11-27，CLI 不再输出 opencode 字段，ocOk=false 自动隐藏），行代码保留。
    ColumnLayout {
        Layout.fillWidth: true
        visible: !root.loading && root.errorType === ""
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.usageLoading && root.usageErrorType !== ""
            text: root.usageErrorType === "bb_browser_not_found" ? "未安装 bb-browser" : (root.usageErrorMessage || root.usageErrorType)
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.Wrap
            font.pointSize: full.fontBase
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: !root.usageLoading && root.usageErrorType === ""
            text: "用量"
            color: Kirigami.Theme.disabledTextColor
            font.bold: true
            font.pointSize: full.fontBase
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.usageLoading && root.usageErrorType === "" && root.ocOk
            PlasmaComponents.Label {
                text: "OC"
                font.bold: true
                font.pointSize: full.fontBase - 2
                color: Kirigami.Theme.positiveTextColor
            }
            PlasmaComponents.Label {
                text: "周 " + (root.ocWeekStatus === "ok" ? root.ocWeekPercent + "%" : "N/A")
                font.pointSize: full.fontCore
                font.bold: true
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: "月 " + (root.ocMonthStatus === "ok" ? root.ocMonthPercent + "%" : "N/A")
                font.pointSize: full.fontCore
                font.bold: true
                horizontalAlignment: Text.AlignRight
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.usageLoading && root.usageErrorType === "" && root.xmkjOk
            PlasmaComponents.Label {
                text: "xmkj"
                font.bold: true
                font.pointSize: full.fontBase - 2
                color: Kirigami.Theme.highlightColor
            }
            PlasmaComponents.Label {
                text: "剩 ¥" + root.xmkjRemainingCny.toFixed(1) + "/" + Math.round(root.xmkjBudgetCny)
                font.pointSize: full.fontCore
                font.bold: true
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: "月 ¥" + root.xmkjMonthCny.toFixed(1)
                font.pointSize: full.fontBase
                horizontalAlignment: Text.AlignRight
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.usageLoading && root.usageErrorType === "" && root.qwenOk
            PlasmaComponents.Label {
                text: "qwen"
                font.bold: true
                font.pointSize: full.fontBase - 2
                color: "#9b59b6"
            }
            PlasmaComponents.Label {
                text: "已用 " + root.qwenUsed + "/" + root.qwenTotal + " (" + root.qwenUsedPct + "%)"
                font.pointSize: full.fontCore
                font.bold: true
                Layout.fillWidth: true
            }
            PlasmaComponents.Label {
                text: "重置 " + root.qwenResetDate.substring(5)
                font.pointSize: full.fontBase - 1
                color: Kirigami.Theme.disabledTextColor
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
