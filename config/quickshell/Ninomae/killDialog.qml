//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Opened by services/ConflictKiller.qml when a program that takes the tray or notifications from the shell is
 * running: NINOMAE_CONFLICTS names which ("trays,notifications"). A well each (Keep / Stop in a strip) and a
 * switch to stop them every time. Closes when nothing is left to answer.
 *   NINOMAE_CONFLICTS=trays,notifications qs -p killDialog.qml   (to see it)
 */
ApplicationWindow {
    id: root
    title: Translation.tr("Shell conflicts")
    visible: conflicts.length > 0
    onClosing: Qt.quit()
    color: Appearance.colors.colLayer0

    readonly property list<string> conflicts: (Quickshell.env("NINOMAE_CONFLICTS") ?? "").split(",").filter(c => c)
    property int answered: 0
    property bool always: false
    onAnsweredChanged: if (answered >= conflicts.length) Qt.quit()

    readonly property int padding: 16
    readonly property real fitHeight: content.implicitHeight + padding * 2
    width: 460
    height: fitHeight
    minimumWidth: 460
    maximumWidth: 460
    minimumHeight: fitHeight
    maximumHeight: fitHeight

    Component.onCompleted: {
        Config.readWriteDelay = 0; // One option at a time
        MaterialThemeLoader.reapplyTheme();
        if (conflicts.length === 0) Qt.callLater(Qt.quit); // Nothing to ask (quitting while loading is ignored)
    }

    component Conflict: GlassWell {
        id: row
        required property string symbol
        required property string text
        required property string description
        required property string kind // In NINOMAE_CONFLICTS
        required property list<string> programs
        required property string option // Config.options.conflictKiller.<option>: stop them every time
        property bool done: false
        visible: root.conflicts.includes(kind) && !done
        function answer() { done = true; root.answered++; }
        Layout.fillWidth: true
        implicitHeight: 62
        radius: 22
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 12
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: row.symbol
                    iconSize: 20
                    fill: 1
                    color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.5)
                }
            }
            Lines { text: row.text; description: row.description }
            GlassStrip {
                StripAction {
                    implicitHeight: 36
                    first: true
                    label: Translation.tr("Keep")
                    onClicked: row.answer()
                }
                StripAction {
                    implicitHeight: 36
                    last: true
                    lit: true
                    label: Translation.tr("Stop")
                    onClicked: {
                        Quickshell.execDetached(["killall", ...row.programs]);
                        if (root.always) Config.options.conflictKiller[row.option] = true;
                        row.answer();
                    }
                }
            }
        }
    }
    component Lines: ColumnLayout { // A name and a line about it
        id: lines
        property string text
        property string description
        Layout.fillWidth: true
        spacing: 0
        StyledText {
            Layout.fillWidth: true
            text: lines.text
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.weight: Font.Medium
            color: Appearance.colors.colInk
        }
        StyledText {
            Layout.fillWidth: true
            text: lines.description
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 11
            color: Appearance.colors.colSubtext
        }
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.padding }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            spacing: 14
            Rectangle {
                implicitWidth: 44
                implicitHeight: 44
                radius: 22
                color: Appearance.colors.colPrimary
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "front_hand"
                    iconSize: 24
                    fill: 1
                    color: Appearance.colors.colOnPrimary
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                StyledText {
                    text: Translation.tr("Programs in the way")
                    font.family: Appearance.font.family.title
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.weight: Font.Black
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("They do a job the shell already does.")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                    wrapMode: Text.Wrap
                }
            }
            RippleButton {
                Layout.alignment: Qt.AlignTop
                implicitWidth: 34
                implicitHeight: 34
                padding: 0
                horizontalPadding: 0
                buttonRadius: height / 2
                colBackground: Appearance.ink(0.05)
                colBackgroundHover: Appearance.ink(0.1)
                colRipple: Appearance.ink(0.16)
                onClicked: root.close()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    text: "close"
                    iconSize: 20
                }
            }
        }

        Conflict {
            symbol: "widgets"
            text: Translation.tr("KDE services")
            description: Translation.tr("Takes over the system tray")
            kind: "trays"
            programs: ["kded6"]
            option: "autoKillTrays"
        }
        Conflict {
            symbol: "notifications"
            text: Translation.tr("Another notification app")
            description: Translation.tr("Shows its own notifications (mako, dunst)")
            kind: "notifications"
            programs: ["mako", "dunst"]
            option: "autoKillNotificationDaemons"
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 58
            radius: 22
            color: Appearance.ink(0.05)
            border { width: 1; color: Appearance.ink(0.1) }
            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 14 }
                spacing: 12
                Lines {
                    text: Translation.tr("Stop them every time the shell starts")
                    description: Translation.tr("Can be turned off in Settings → Advanced")
                }
                StyledSwitch {
                    checked: root.always
                    onClicked: root.always = checked
                }
            }
        }
    }
}
