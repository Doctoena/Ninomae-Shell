pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * An app on Settings → Startup: how it opens and how it's doing, then small actions and its switch, as a window rule's
 * row. A click opens it up: where it opens, as tiles with small pictures (its window, the tray, a workspace).
 */
Item {
    id: root
    required property var app // One of StartupApps.apps
    property bool open: false
    signal clicked()
    readonly property string name: DesktopEntries.byId(app.id)?.name ?? app.id
    readonly property bool failed: app.on && !app.running && (app.went === "closed" || app.went === "missing" || !app.installed)
    readonly property string opens: app.how === "tray" ? Translation.tr("Opens in the tray")
        : app.how === "workspace" ? Translation.tr("Opens on workspace %1").arg(app.workspace) : Translation.tr("Opens in its window")
    readonly property string about: app.offered ? Translation.tr("It asked to start with your PC")
        : failed ? (app.went === "closed" && app.installed ? Translation.tr("Closed right after it started") : Translation.tr("It isn't installed any more"))
        : app.on && app.running ? Translation.tr("%1 · Running now").arg(opens)
        : app.on && app.went === "starting" ? Translation.tr("%1 · Starting").arg(opens) : opens
    readonly property bool lit: rowHover.hovered || open
    Layout.fillWidth: true
    implicitHeight: rowColumn.implicitHeight

    component Choice: RippleButton { // A picture and its name
        id: choice
        property string kind
        property string label
        property bool can: true
        readonly property bool chosen: root.app.how === kind
        default property alias pictures: pictureRow.data
        Layout.fillWidth: true
        implicitWidth: choiceRow.implicitWidth + 28
        implicitHeight: 54
        padding: 0
        horizontalPadding: 0 // Qt adds 2 px at the sides, which the outline showed
        buttonRadius: Appearance.rounding.inWell
        colBackground: chosen ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
        colBackgroundHover: chosen ? Appearance.colors.colLayer3AccentHover : Appearance.ink(can ? 0.09 : 0.04)
        rippleEnabled: can
        pointingHandCursor: can
        onClicked: if (can) StartupApps.change(root.app.id, { how: kind })
        StyledToolTip {
            text: Translation.tr("%1 can't start in the tray from here. Its own settings may have it").arg(root.name)
            extraVisibleCondition: !choice.can
        }
        contentItem: Item {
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
            Rectangle {
                anchors.fill: parent
                visible: choice.chosen
                radius: Appearance.rounding.inWell
                color: "transparent"
                border { width: 1.5; color: Appearance.colors.colPrimary }
            }
        }
    }

    ColumnLayout {
        id: rowColumn
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 0
        Item {
            Layout.fillWidth: true
            implicitHeight: rowContent.implicitHeight + 24
            HoverHandler { id: rowHover }
            Rectangle { // Pointed at, or open: a soft wash
                anchors.fill: parent
                radius: Appearance.rounding.inWell
                color: Appearance.colors.colWellRowHover
                opacity: root.lit ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clicked()
            }
            RowLayout {
                id: rowContent
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 14 }
                spacing: 14
                KeybindIcon {
                    size: 32
                    picture: KeybindInfo.appIcon(root.app.id)
                    opacity: root.app.on ? 1 : Appearance.fadeOff
                }
                RowText {
                    text: root.name
                    description: root.about
                    descriptionSymbol: root.failed ? "error" : ""
                    descriptionColor: root.failed ? Appearance.colors.colError : Appearance.colors.colSubtextGlass
                    opacity: root.app.on || root.app.offered ? 1 : Appearance.fadeOff
                }
                RippleButtonWithIcon {
                    visible: root.failed && root.app.installed
                    materialIcon: "refresh"
                    mainText: Translation.tr("Try again")
                    onClicked: StartupApps.start(root.app.id)
                }
                RowLayout {
                    spacing: 4
                    RuleAction {
                        symbol: root.open ? "expand_less" : "expand_more"
                        lit: root.lit
                        tip: root.open ? Translation.tr("Close") : Translation.tr("Where it opens")
                        onClicked: root.clicked()
                    }
                    RuleAction {
                        symbol: "delete"
                        lit: root.lit
                        tip: Translation.tr("Take it off the list")
                        onClicked: StartupApps.remove(root.app.id)
                    }
                }
                StyledSwitch {
                    sizeScale: 0.6
                    checked: root.app.on
                    onClicked: {
                        StartupApps.change(root.app.id, { on: checked });
                        checked = Qt.binding(() => root.app.on);
                    }
                }
            }
        }
        RowLayout {
            visible: root.open
            Layout.margins: 12
            Layout.topMargin: 8
            spacing: 4
            Choice {
                id: windowChoice
                kind: "window"
                label: Translation.tr("Window")
                StartupPicture { chosen: windowChoice.chosen; hovered: windowChoice.hovered }
            }
            Choice {
                id: trayChoice
                kind: "tray"
                label: Translation.tr("Tray")
                can: root.app.tray
                StartupPicture { kind: "tray"; chosen: trayChoice.chosen; hovered: trayChoice.hovered && trayChoice.can }
            }
            Choice {
                id: workspaceChoice
                kind: "workspace"
                label: Translation.tr("Workspace")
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
