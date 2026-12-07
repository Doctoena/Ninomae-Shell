import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row with a level, on one line (L2): its circle (a symbol, or an app's icon), the name over the
 * line about it in a 160 px column, so every row's slider lines up, the slider and its % joined (CapsuleSlider: typed
 * in on a click), then `trailing` (a device menu). With `canMute` the circle is Mute (muteClicked): filled while the sound is
 * on; an app's icon fades and gets a badge while muted. Every step (0–1) comes out in moved().
 */
SettingsCard {
    id: root
    property string text
    property string description
    property string descriptionSymbol: ""
    property var descriptionColor: undefined
    property bool oneLine: false // The name and its line each on one line
    property string symbol // On the squircle
    property string iconSource: "" // An app's icon, on the squircle instead
    property bool accent: false // A lit squircle (with canMute: while not muted)
    property bool canMute: false
    property bool muted: false
    property string tip: ""
    property real level: 0
    property real meter: -1 // The sound coming through, inside the slider's fill (a mic's level): 0–1, −1 for none
    default property alias trailing: trailingRow.data
    signal moved(real value)
    signal muteClicked()

    // While dragged, the slider follows the pointer, not the value's echo (PipeWire rounds it, which made it jumpy)
    property real dragLevel: 0
    readonly property real shownLevel: slider.pressed ? dragLevel : level
    verticalPadding: 9
    leftPadding: 12
    rightPadding: 12

    content: RowLayout {
        Layout.fillWidth: true
        spacing: 12
        opacity: root.enabled ? 1 : 0.4
        Item { // The circle: Mute with canMute
            implicitWidth: 34
            implicitHeight: 34
            RowSquircle {
                anchors.fill: parent
                symbol: root.iconSource !== "" ? "" : root.symbol
                accent: root.accent && !(root.canMute && root.muted)
                opacity: root.iconSource !== "" && root.muted ? 0.45 : 1
                Image {
                    anchors.centerIn: parent
                    visible: root.iconSource !== ""
                    width: 24
                    height: 24
                    sourceSize: Qt.size(48, 48)
                    source: root.iconSource
                }
            }
            Rectangle { // An app muted: a badge on its icon
                visible: root.iconSource !== "" && root.muted
                anchors { right: parent.right; bottom: parent.bottom; margins: -3 }
                width: 18
                height: 18
                radius: 9
                color: Appearance.colors.colLayer1
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "volume_off"
                    iconSize: 12
                    fill: 1
                    color: Appearance.colors.colSubtext
                }
            }
            MouseArea {
                id: muteArea
                anchors.fill: parent
                enabled: root.canMute
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.muteClicked()
            }
            StyledToolTip {
                text: root.tip
                extraVisibleCondition: root.tip !== "" && muteArea.containsMouse
            }
        }
        RowText {
            Layout.fillWidth: false
            Layout.preferredWidth: 160 // One column for every row's name, so the sliders line up
            Layout.maximumWidth: 160
            text: root.text
            description: root.description
            descriptionSymbol: root.descriptionSymbol
            oneLine: root.oneLine
            descriptionColor: root.descriptionColor ?? (glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext)
            color: root.muted ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
        }
        CapsuleSlider {
            id: slider
            Layout.leftMargin: 2
            level: root.shownLevel
            figureScale: 100
            unit: "%"
            dimmed: root.muted
            meter: root.meter
            meterInFill: true
            onMoved: value => {
                root.dragLevel = value;
                root.moved(value);
            }
            onAccepted: figure => root.moved(figure / 100)
        }
        RowLayout {
            id: trailingRow
            Layout.fillWidth: false // A layout stretches by default: it took half the slider's room
            // Nothing shown in it (one device): no gap for it either. From what's in it, not its own width: hidden, it
            // measures nothing, and something in it that grew later (the mic's end) never brought it back
            visible: children.some(child => child.implicitWidth > 0)
            spacing: 6
        }
    }
}
