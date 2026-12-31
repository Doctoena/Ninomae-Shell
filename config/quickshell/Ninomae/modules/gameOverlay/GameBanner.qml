import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// The game, at the in-game overlay's top: its banner art (a faint controller without), its name, this session's and
// all-time hours, and over a fullscreen game (showStatus) the clock and battery the hidden bar would show
ClippingRectangle {
    id: root
    property string art: ""
    property string gameName: ""
    property string sessionText: ""
    property bool showStatus: false
    property string totalText: ""
    implicitHeight: 112
    radius: 18
    color: Appearance.m3colors.darkmode ? Qt.rgba(1, 1, 1, 0.05) : Appearance.colors.colArtShade // Without art its words are still white
    MaterialSymbol {
        visible: root.art === ""
        anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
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
        sourceSize.width: 1280
    }
    Rectangle { // Keeps the words readable on any art
        anchors.fill: parent
        visible: root.art !== ""
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 0.1) }
            GradientStop { position: 0.75; color: "transparent" }
        }
    }
    Rectangle { // Its fine rim
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
    }
    ColumnLayout {
        anchors { left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 18; verticalCenter: parent.verticalCenter }
        spacing: 4
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.gameName
            textFormat: Text.PlainText
            font.family: Appearance.font.family.title
            font.pixelSize: 26
            font.weight: Font.Black
            color: "white"
        }
        StyledText {
            Layout.fillWidth: true
            text: [root.sessionText, root.totalText].filter(t => t).join("  ·  ")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Qt.rgba(1, 1, 1, 0.82)
        }
    }
    Row { // The clock and battery, over a fullscreen game
        visible: root.showStatus
        anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
        spacing: 5
        OverlayTag {
            implicitHeight: 28
            textSize: 13
            text: DateTime.time
        }
        OverlayTag {
            readonly property bool low: !Battery.isPluggedIn && Battery.percent <= 20
            visible: Battery.available
            implicitHeight: 28
            textSize: 13
            symbol: Battery.isPluggedIn ? "battery_charging_full" : low ? "battery_alert" : "battery_full"
            text: Battery.percent + "%"
            colour: low ? Appearance.colors.colError : "white"
            symbolColour: colour
        }
    }
}
