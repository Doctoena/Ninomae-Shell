import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// The top of the in-game overlay's panel: the game's banner art (a faint controller without), its name, this
// session's and all-time hours as chips, and over a fullscreen game (showStatus) the clock and battery the hidden bar
// would show, in its corner
ClippingRectangle {
    id: root
    property string art: ""
    property string gameName: ""
    property string sessionText: ""
    property bool showStatus: false
    property string totalText: ""
    implicitHeight: 150
    radius: 24
    color: Appearance.m3colors.darkmode ? Qt.rgba(1, 1, 1, 0.05) : Appearance.colors.colArtShade // Without art its words are still white
    MaterialSymbol {
        visible: root.art === ""
        anchors { left: parent.left; top: parent.top; margins: 14 }
        text: "sports_esports"
        iconSize: 72
        color: ColorUtils.transparentize(Appearance.colors.colArtAccent, 0.6)
    }
    Image {
        anchors.fill: parent
        visible: root.art !== ""
        source: root.art !== "" ? "file://" + root.art : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 900
    }
    Rectangle { // Keeps the text readable on any art
        anchors.fill: parent
        visible: root.art !== ""
        gradient: Gradient {
            GradientStop { position: 0.3; color: "transparent" }
            GradientStop { position: 1.0; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 0.08) }
        }
    }
    Rectangle { // Its fine rim
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.14) }
    }
    Rectangle { // The clock and battery, over a fullscreen game
        visible: root.showStatus
        anchors { right: parent.right; top: parent.top; margins: 10 }
        implicitWidth: statusRow.implicitWidth + 20
        implicitHeight: 28
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.25)
        border { width: 1; color: Appearance.ink(0.14) }
        RowLayout {
            id: statusRow
            anchors.centerIn: parent
            spacing: 10
            StyledText {
                text: DateTime.time
                font.family: Appearance.font.family.numbers
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Row {
                visible: Battery.available
                spacing: 3
                readonly property bool low: !Battery.isPluggedIn && Battery.percent <= 20
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.isPluggedIn ? "battery_charging_full" : parent.low ? "battery_alert" : "battery_full"
                    iconSize: 16
                    color: parent.low ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.percent + "%"
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: parent.low ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                }
            }
        }
    }
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
        spacing: 5
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 2
            elide: Text.ElideRight
            text: root.gameName
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.huge
            font.weight: Font.Black
            color: "white"
        }
        RowLayout {
            spacing: 6
            OverlayTag { visible: root.sessionText !== ""; lit: true; symbol: "schedule"; text: root.sessionText }
            OverlayTag { visible: root.totalText !== ""; text: root.totalText }
        }
    }
}
