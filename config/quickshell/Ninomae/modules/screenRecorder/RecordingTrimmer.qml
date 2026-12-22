pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell.Widgets

/**
 * Trimming a recording (the bar's drawer, the recorder window): the video playing in the part kept, the length as a
 * line with a handle at each end, how much is kept, Cancel and Save trim. Saving makes "… (trim).mp4" beside it
 * (services/ScreenRecorder.qml trim), the recording itself is never changed. `finished` either way.
 */
ColumnLayout {
    id: root
    property string file
    property real seconds
    property real radius: 16
    signal finished()
    property real trimStart: 0 // ms
    property real trimEnd: seconds * 1000
    readonly property real length: Math.max(1, seconds * 1000)
    spacing: 10

    ClippingRectangle {
        Layout.fillWidth: true
        implicitHeight: width * 9 / 16
        radius: root.radius
        color: Appearance.recess(0.3)
        Video {
            id: video
            anchors.fill: parent
            source: root.file ? `file://${root.file}` : ""
            fillMode: VideoOutput.PreserveAspectFit
            autoPlay: true
            onPositionChanged: if (position >= root.trimEnd || position < root.trimStart - 250) video.seek(root.trimStart)
        }
    }
    Connections {
        target: root
        function onTrimStartChanged() { video.seek(root.trimStart); }
        function onTrimEndChanged() { video.seek(Math.max(root.trimStart, root.trimEnd - 1500)); }
    }

    Item { // The length, the part kept lit between two handles
        id: bar
        Layout.fillWidth: true
        implicitHeight: 28
        function xOf(ms) { return ms / root.length * width; }
        function msAt(x) { return Math.max(0, Math.min(root.length, x / width * root.length)); }
        Rectangle {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            height: 6
            radius: 3
            color: Appearance.ink(0.12)
        }
        Rectangle {
            x: bar.xOf(root.trimStart)
            width: bar.xOf(root.trimEnd) - x
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            color: Appearance.colors.colPrimary
        }
        Rectangle { // Where it's playing
            x: bar.xOf(video.position) - 1
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 14
            radius: 1
            color: Appearance.colors.colOnLayer0
        }
        Repeater {
            model: 2 // The start, the end
            MouseArea {
                id: handle
                required property int index
                x: bar.xOf(index === 0 ? root.trimStart : root.trimEnd) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 28
                cursorShape: Qt.SizeHorCursor
                hoverEnabled: true
                onPositionChanged: mouse => {
                    if (!pressed) return;
                    const ms = bar.msAt(mapToItem(bar, mouse.x, 0).x);
                    if (index === 0) root.trimStart = Math.min(ms, root.trimEnd - 1000);
                    else root.trimEnd = Math.max(ms, root.trimStart + 1000);
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 24
                    radius: 4
                    color: handle.pressed || handle.containsMouse ? Appearance.colors.colPrimary : "white"
                    border { width: 2; color: Appearance.colors.colPrimary }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 1
        StyledText {
            text: Translation.tr("Keeping %1 of %2").arg(ScreenRecorder.clock(Math.round((root.trimEnd - root.trimStart) / 1000)))
                .arg(ScreenRecorder.clock(root.seconds))
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Translation.tr("Drag the ends. It's saved as a new file beside this one")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        RippleButtonWithIcon {
            Layout.fillWidth: true
            materialIcon: "close"
            mainText: Translation.tr("Cancel")
            onClicked: root.finished()
        }
        RippleButtonWithIcon {
            Layout.fillWidth: true
            materialIcon: "content_cut"
            mainText: Translation.tr("Save trim")
            onClicked: {
                ScreenRecorder.trim(root.file, root.trimStart / 1000, root.trimEnd / 1000);
                root.finished();
            }
        }
    }
}
