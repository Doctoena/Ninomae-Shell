import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire

// The in-game overlay's list of outputs, in its side drawer: a capsule each, its icon on a round, the one in use lit
// with a check. A click moves the sound there (picked)
ColumnLayout {
    id: root
    property var outputs: []
    property var iconFor: node => "speaker"
    signal picked()
    spacing: 6
    OverlayPanelTitle {
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.topMargin: 2
        icon: "volume_up"
        text: Translation.tr("Play sound through")
    }
    Repeater {
        model: root.outputs
        RippleButton {
            id: outputRow
            required property var modelData
            readonly property bool inUse: modelData === Pipewire.defaultAudioSink
            Layout.fillWidth: true
            implicitHeight: 42
            padding: 0
            horizontalPadding: 0 // The style's own is padding + 2
            buttonRadius: height / 2
            colBackground: Appearance.ink(inUse ? 0 : 0.05)
            colBackgroundHover: Appearance.ink(0.1)
            colRipple: Appearance.ink(0.16)
            onClicked: {
                Pipewire.preferredDefaultAudioSink = modelData;
                root.picked();
            }
            contentItem: Item {
                LitCapsule {
                    anchors.fill: parent
                    visible: outputRow.inUse
                    strength: 1.9
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 5; rightMargin: 14 }
                    spacing: 11
                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 16
                        color: outputRow.inUse ? Appearance.colors.colPrimary : Appearance.ink(0.08)
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.iconFor(outputRow.modelData)
                            iconSize: 18
                            fill: 1
                            color: outputRow.inUse ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: outputRow.modelData.description || outputRow.modelData.name
                        color: outputRow.inUse ? Appearance.colors.colInk : Appearance.colors.colOnLayer0
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    MaterialSymbol {
                        visible: outputRow.inUse
                        text: "check"
                        iconSize: 18
                        color: Appearance.colors.colPrimary
                    }
                }
            }
        }
    }
}
