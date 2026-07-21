import QtQuick
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

PlasmaComponents.ToolButton {
    id: compact
    checkable: true
    checked: root.expanded
    onClicked: root.expanded = !root.expanded
    display: PlasmaComponents.ToolButton.IconOnly
    // The panel latches the compact width at load and never re-flows. The label's
    // implicitWidth can be under-measured then (bold +2 font metrics resolve late),
    // so floor it with a font-scaled gridUnit value the first latch is wide enough.
    implicitWidth: Math.max(contentBox.implicitWidth, Kirigami.Units.gridUnit * 3)

    PlasmaComponents.ToolTip {
        text: root.recentCount > 0
              ? "活跃(30秒): " + root.activeCount + "  ·  近5分钟: " + root.recentCount
              : "OpenCode Status"
    }

    // The number lives in contentItem (the one slot proven to draw — overlay
    // children of a ToolButton never showed). Icon and number are stacked and the
    // size is the max of both, so the width is fixed from load and never re-flows
    // when the count appears/disappears (a growing RowLayout got clipped by the
    // panel, which keeps the width it first allocated).
    contentItem: Item {
        id: contentBox
        implicitWidth: Math.max(statusIcon.implicitWidth, runningLabel.implicitWidth)
        implicitHeight: Math.max(statusIcon.implicitHeight, runningLabel.implicitHeight)

        Kirigami.Icon {
            id: statusIcon
            anchors.centerIn: parent
            visible: root.recentCount === 0
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: Kirigami.Units.iconSizes.smallMedium
            source: root.loading ? "view-refresh" : "applications-development"
        }

        // text stays bound even when hidden, so its implicitWidth reserves the
        // "N | N" space from load and the panel never clips a later wider value.
        PlasmaComponents.Label {
            id: runningLabel
            anchors.centerIn: parent
            visible: root.recentCount > 0
            text: root.activeCount + " | " + root.recentCount
            color: Kirigami.Theme.positiveTextColor
            font.bold: true
            font.pointSize: Kirigami.Theme.defaultFont.pointSize + 2
        }
    }

    PlasmaComponents.Label {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.errorType !== ""
        text: "!"
        color: Kirigami.Theme.negativeTextColor
        font.bold: true
    }
}
