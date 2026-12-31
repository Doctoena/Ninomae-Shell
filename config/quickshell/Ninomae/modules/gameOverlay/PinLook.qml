import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// One of the looks the in-game overlay's pin can have, while setting it up: a little screen with that look where it
// would sit (`place`), and its name. Tinted when it's the one (`lit`)
OverlayPiece {
    id: root
    property string look
    property string place
    property string label
    property string tip
    readonly property color mark: lit ? Appearance.colors.colPrimary : Appearance.ink(0.5)
    signal clicked()
    alone: true
    cap: 16
    pointed: mouse.containsMouse
    implicitHeight: 92
    Rectangle {
        id: screen
        anchors.horizontalCenter: parent.horizontalCenter
        y: 11
        width: 92
        height: 50
        radius: 9
        color: Qt.rgba(0, 0, 0, 0.4)
        border { width: 1; color: Appearance.ink(0.12) }
        Rectangle {
            id: shape
            // Against its edge, or a little off it: as Pin
            readonly property int offX: root.look === "side" ? 0 : root.look === "line" ? 10 : 7
            readonly property int offY: root.look === "line" ? 0 : 7
            readonly property bool atTop: root.place.startsWith("t")
            readonly property bool atBottom: root.place.startsWith("b")
            readonly property bool atLeft: root.place.endsWith("l")
            readonly property bool atRight: root.place.endsWith("r")
            readonly property bool hung: root.look === "line"
            readonly property bool sideways: root.look === "side"
            x: atLeft ? offX : atRight ? parent.width - width - offX : (parent.width - width) / 2
            y: atTop ? offY : atBottom ? parent.height - height - offY : (parent.height - height) / 2
            width: hung ? 48 : sideways ? 10 : root.look === "card" ? 34 : figure.implicitWidth
            height: hung ? 9 : sideways ? 28 : root.look === "card" ? 20 : 12
            color: root.look === "quiet" ? "transparent" : root.mark
            topLeftRadius: hung && atTop || sideways && atLeft ? 0 : 4
            topRightRadius: hung && atTop || sideways && atRight ? 0 : 4
            bottomLeftRadius: hung && atBottom || sideways && atLeft ? 0 : 4
            bottomRightRadius: hung && atBottom || sideways && atRight ? 0 : 4
            Row { // The card's graph
                visible: root.look === "card"
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                spacing: 2
                Repeater {
                    model: [5, 8, 6, 10, 7, 9]
                    Rectangle {
                        required property int modelData
                        anchors.bottom: parent.bottom
                        width: 2
                        height: modelData
                        color: Qt.rgba(0, 0, 0, 0.65)
                    }
                }
            }
            StyledText { // Only the frame rate, with nothing behind it
                id: figure
                visible: root.look === "quiet"
                anchors.centerIn: parent
                text: "60"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: root.mark
            }
        }
    }
    StyledText {
        anchors { left: parent.left; right: parent.right; margins: 4; top: screen.bottom; topMargin: 6 }
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.DemiBold
        color: root.lit ? Appearance.colors.colPrimary : Appearance.colors.colInk
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    StyledToolTip {
        extraVisibleCondition: mouse.containsMouse && root.tip !== ""
        text: root.tip
    }
}
