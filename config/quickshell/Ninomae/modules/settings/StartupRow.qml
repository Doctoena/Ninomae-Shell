pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * An app on Settings → Startup: a slim piece that says how it opens, with its switch. A click opens it up: how it's
 * doing, and on a darker foot, where it opens, as small pictures (its window, the tray, a workspace).
 */
Rectangle {
    id: root
    required property var app // One of StartupApps.apps
    property bool open: false
    property bool first: false
    property bool last: false
    signal clicked()
    readonly property var entry: DesktopEntries.byId(app.id)
    readonly property string name: entry?.name ?? app.id
    readonly property bool failed: app.on && !app.running && (app.went === "closed" || app.went === "missing" || !app.installed)
    readonly property string problem: app.went === "closed" && app.installed ? Translation.tr("Closed right after it started") : Translation.tr("It isn't installed any more")
    readonly property string state: app.offered ? Translation.tr("It asked to start with your PC")
        : failed ? problem
        : app.running ? Translation.tr("Running")
        : app.went === "starting" ? Translation.tr("Starting")
        : app.on ? Translation.tr("Starts the next time you log in") : Translation.tr("Off")
    readonly property string opens: app.how === "tray" ? Translation.tr("In the tray")
        : app.how === "workspace" ? Translation.tr("Workspace %1").arg(app.workspace) : Translation.tr("In its window")
    Layout.fillWidth: true
    implicitHeight: head.height + (open ? foot.height + 6 : 0)
    Behavior on implicitHeight { NumberAnimation { duration: Appearance.durations.quick; easing.type: Easing.OutCubic } }
    clip: true
    topLeftRadius: first ? 22 : 6
    topRightRadius: topLeftRadius
    bottomLeftRadius: last ? 22 : 6
    bottomRightRadius: bottomLeftRadius
    color: open ? Appearance.colors.colLayer3Accent : Appearance.ink(area.containsMouse ? 0.1 : app.on ? 0.065 : 0.03)
    Behavior on color { ColorAnimation { duration: 120 } }

    component Choice: Rectangle { // A picture and its name
        id: choice
        property string kind
        property string label
        property bool can: true
        readonly property bool chosen: root.app.how === kind
        Layout.fillWidth: true
        implicitWidth: choiceRow.implicitWidth + 28
        implicitHeight: 50
        radius: 6
        color: Appearance.ink(chosen ? 0.12 : choiceArea.containsMouse && can ? 0.09 : 0.05)
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: choiceArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: choice.can ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (choice.can) StartupApps.change(root.app.id, { how: choice.kind })
        }
        StyledToolTip {
            text: Translation.tr("%1 can't start in the tray from here. Its own settings may have it").arg(root.name)
            extraVisibleCondition: !choice.can && choiceArea.containsMouse
        }
        default property alias pictures: pictureRow.data
        Row {
            id: choiceRow
            anchors.centerIn: parent
            spacing: 12
            opacity: choice.can ? 1 : Appearance.fadeOff
            Row {
                id: pictureRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: choice.label
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: choice.chosen ? Font.DemiBold : Font.Normal
                color: choice.chosen ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
            }
        }
        readonly property bool hovered: choiceArea.containsMouse && can
    }

    Item {
        id: head
        width: parent.width
        height: 58
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 16 }
            spacing: 14
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 12
                color: Appearance.ink(root.app.on ? 0.09 : 0.04)
                KeybindIcon {
                    anchors.centerIn: parent
                    size: 26
                    picture: KeybindInfo.appIcon(root.app.id)
                    opacity: root.app.on || root.open ? 1 : Appearance.fadeOff
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.name
                    font.weight: Font.DemiBold
                    color: root.app.on || root.open ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtextGlass
                }
                RowLayout {
                    visible: root.open || root.failed || root.app.offered
                    spacing: 5
                    MaterialSymbol {
                        visible: root.failed
                        text: "error"
                        iconSize: 15
                        fill: 1
                        color: Appearance.colors.colError
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.state
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: root.failed ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                    }
                }
            }
            RippleButton {
                visible: root.failed && root.app.installed
                implicitHeight: 34
                buttonRadius: 17
                horizontalPadding: 14
                colBackground: Appearance.colors.colError
                colBackgroundHover: Qt.lighter(Appearance.colors.colError, 1.06)
                onClicked: StartupApps.start(root.app.id)
                contentItem: Row {
                    spacing: 6
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "refresh"; iconSize: 17; color: Appearance.colors.colOnError }
                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Try again"); font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: Appearance.colors.colOnError }
                }
            }
            RowLayout { // Slim, it says how it opens. Open, the pictures do
                visible: root.app.on && !root.open
                spacing: 6
                MaterialSymbol {
                    text: root.app.how === "tray" ? "expand_circle_down" : root.app.how === "workspace" ? "grid_view" : "web_asset"
                    iconSize: 17
                    color: Appearance.colors.colSubtextGlass
                }
                StyledText {
                    text: root.opens
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
            }
            RuleAction {
                visible: root.open
                symbol: "delete"
                lit: true
                tip: Translation.tr("Take it off the list")
                onClicked: StartupApps.remove(root.app.id)
            }
            StyledSwitch {
                checked: root.app.on
                onClicked: {
                    StartupApps.change(root.app.id, { on: checked });
                    checked = Qt.binding(() => root.app.on);
                }
            }
        }
    }
    Rectangle {
        id: foot
        visible: root.implicitHeight > head.height
        x: 6
        y: head.height
        width: parent.width - 12
        height: 62
        topLeftRadius: 14
        topRightRadius: 14
        bottomLeftRadius: root.last ? 17 : 14
        bottomRightRadius: bottomLeftRadius
        color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.45)
        RowLayout {
            anchors { fill: parent; margins: 6 }
            spacing: 3
            Choice {
                id: windowChoice
                kind: "window"
                label: Translation.tr("Window")
                topLeftRadius: 11
                bottomLeftRadius: 11
                StartupPicture { chosen: windowChoice.chosen; hovered: windowChoice.hovered }
            }
            Choice {
                id: trayChoice
                kind: "tray"
                label: Translation.tr("Tray")
                can: root.app.tray
                StartupPicture { kind: "tray"; chosen: trayChoice.chosen; hovered: trayChoice.hovered }
            }
            Choice {
                id: workspaceChoice
                kind: "workspace"
                label: Translation.tr("Workspace")
                topRightRadius: 11
                bottomRightRadius: 11
                Repeater {
                    model: 5
                    StartupPicture {
                        id: screen
                        required property int index
                        kind: "workspace"
                        number: index + 1
                        chosen: workspaceChoice.chosen && root.app.workspace === number
                        hovered: screenArea.containsMouse
                        MouseArea {
                            id: screenArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: StartupApps.change(root.app.id, { how: "workspace", workspace: screen.number })
                        }
                    }
                }
            }
        }
    }
}
