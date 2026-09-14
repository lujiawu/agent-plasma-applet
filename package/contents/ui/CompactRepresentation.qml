import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore

PlasmaComponents.ToolButton {
    id: compact
    checkable: true
    checked: root.expanded
    onClicked: root.expanded = !root.expanded
    display: PlasmaComponents.ToolButton.IconOnly
    // Fixed 4x gridUnit-wide slot so the three dot+count groups are never
    // clipped by the panel layout. Vertical panels keep the width the panel
    // gives them (0 minimum) instead of forcing a horizontal slot width.
    Layout.minimumWidth: Plasmoid.formFactor === PlasmaCore.Types.Horizontal ? Kirigami.Units.gridUnit * 4 : 0
    Layout.preferredWidth: Kirigami.Units.gridUnit * 4
    Layout.maximumWidth: Kirigami.Units.gridUnit * 4
    implicitWidth: Kirigami.Units.gridUnit * 4

    background: Rectangle {
        radius: Kirigami.Units.smallSpacing
        color: "transparent"
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius
            color: root.tideColor()
            opacity: root.tideAvailable ? 0.30 : 0
        }
        Rectangle {
            width: 3
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: width / 2
            color: root.tideColor()
            visible: root.tideAvailable
        }
    }

    // The badge lives in contentItem (the one slot proven to draw — overlay
    // children of a ToolButton never showed). Icon and badge are stacked and the
    // size is the max of both, so the width is fixed from load and never re-flows
    // when counts appear/disappear (a growing RowLayout got clipped by the panel,
    // which keeps the width it first allocated).
    contentItem: Item {
        id: contentBox
        implicitWidth: Math.max(statusIcon.implicitWidth, badgeRow.implicitWidth)
        implicitHeight: Math.max(statusIcon.implicitHeight, badgeRow.implicitHeight)

        Kirigami.Icon {
            id: statusIcon
            anchors.centerIn: parent
            visible: !root.dataAvailable && root.totalCount === 0
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: Kirigami.Units.iconSizes.smallMedium
            source: root.loading ? "view-refresh" : "applications-development"
        }

        // text stays bound even when hidden, so its implicitWidth reserves the
        // badge space from load and the panel never clips a later wider value.
        RowLayout {
            id: badgeRow
            anchors.centerIn: parent
            visible: root.totalCount > 0
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: [
                    { color: root.statusColor("working"), count: root.counts.working || 0 },
                    { color: root.statusColor("blocked"), count: root.counts.blocked || 0 },
                    { color: root.statusColor("done"), count: root.counts.done || 0 }
                ]
                RowLayout {
                    spacing: 2
                    Rectangle {
                        width: 6
                        height: 6
                        radius: width / 2
                        color: modelData.color
                        Layout.alignment: Qt.AlignVCenter
                    }
                    PlasmaComponents.Label {
                        text: modelData.count
                        color: Kirigami.Theme.textColor
                        font.bold: true
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }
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
