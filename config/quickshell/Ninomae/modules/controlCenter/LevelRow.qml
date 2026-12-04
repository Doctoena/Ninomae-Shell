import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * A control centre row with a level, on one line (P1b): its squircle (a symbol, or an app's icon), the name over the
 * line about it in a column of `nameWidth`, Settings' slider (RowSlider) and its figure in a lit chip (ValueChip, typed
 * in, as a %), then `trailing` (a device menu). With `canMute` the squircle is Mute (muteClicked): lit while the
 * sound is on; an app's icon fades and gets a badge while muted. Every step (0–1) comes out in moved().
 */
SettingsCard {
    id: root
    property string text
    property string description
    property string descriptionSymbol: ""
    property var descriptionColor: undefined
    property string symbol // On the squircle
    property string iconSource: "" // An app's icon, on the squircle instead
    property bool accent: false // A lit squircle (with canMute: while not muted)
    property bool canMute: false
    property bool muted: false
    property string tip: ""
    property real level: 0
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
        Item { // The squircle: Mute with canMute
            implicitWidth: 36
            implicitHeight: 36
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
            descriptionColor: root.descriptionColor ?? (glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext)
            color: root.muted ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
        }
        RowSlider {
            id: slider
            Layout.fillWidth: true
            level: root.shownLevel
            opacity: root.muted ? 0.4 : 1
            onMoved: value => {
                root.dragLevel = value;
                root.moved(value);
            }
        }
        ValueChip {
            minWidth: 62
            implicitHeight: 32
            textSize: 14
            unit: "%"
            value: Math.round(root.shownLevel * 100)
            dimmed: root.muted
            onAccepted: newValue => root.moved(newValue / 100)
        }
        RowLayout {
            id: trailingRow
            Layout.fillWidth: false // A layout stretches by default: it took half the slider's room
            visible: implicitWidth > 0 // Nothing shown in it (one device): no gap for it either
            spacing: 6
        }
    }
}
