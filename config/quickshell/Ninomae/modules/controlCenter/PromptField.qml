import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// A PageCard's field, the password prompt's: a soft tint of the accent with an icon, what's typed or shown (put inside),
// the eye when there's something to hide, and the one solid button, its symbol turning while it's `busy`
Rectangle {
    id: root
    required property PageCard card // Its colours
    property string symbol
    default property alias contents: holder.data
    property bool secret: false // The eye, switching `shown`
    property bool shown: false
    property string action
    property string actionSymbol: "arrow_forward"
    property bool ready: true
    property bool busy: false
    signal go()
    Layout.fillWidth: true
    implicitHeight: Math.max(52, holder.childrenRect.height + 20)
    radius: 26
    color: card.fill
    border { width: 1; color: card.rim }
    RowLayout {
        anchors { fill: parent; leftMargin: 17; rightMargin: 6 }
        spacing: 12
        MaterialSymbol {
            text: root.symbol
            iconSize: 20
            fill: 1
            color: root.card.tint
        }
        Item {
            id: holder
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
        RippleButton {
            visible: root.secret
            implicitWidth: 30
            implicitHeight: 30
            buttonRadius: 15
            colBackground: "transparent"
            colBackgroundHover: Appearance.ink(0.1)
            colRipple: Appearance.ink(0.16)
            focusPolicy: Qt.NoFocus // Keys stay in the field
            onClicked: root.shown = !root.shown
            StyledToolTip { text: root.shown ? Translation.tr("Hide password") : Translation.tr("Show password") }
            contentItem: Item {
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.shown ? "visibility_off" : "visibility"
                    iconSize: 18
                    color: Appearance.colors.colSubtext
                }
            }
        }
        RippleButton {
            id: goButton
            readonly property bool lit: root.ready || root.busy
            readonly property color ink: lit ? root.card.inkOnTint : Appearance.colors.colSubtext
            implicitWidth: goRow.implicitWidth + 36
            implicitHeight: 40
            padding: 0
            horizontalPadding: 0
            buttonRadius: 20
            focusPolicy: Qt.NoFocus
            colBackground: lit ? root.card.tint : Appearance.ink(0.08)
            colBackgroundHover: lit ? ColorUtils.mix(root.card.tint, Appearance.colors.colInk, 0.88) : colBackground
            colRipple: ColorUtils.transparentize(ink, 0.8)
            onClicked: if (root.ready && !root.busy) root.go()
            contentItem: Item {
                RowLayout {
                    id: goRow
                    anchors.centerIn: parent
                    spacing: 6
                    StyledText {
                        text: root.action
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.DemiBold
                        color: goButton.ink
                    }
                    MaterialSymbol {
                        text: root.busy ? "progress_activity" : root.actionSymbol
                        iconSize: 18
                        color: goButton.ink
                        id: goSymbol
                        Timer { // In steps: a smooth turn redraws the window at the screen's rate
                            interval: 33
                            repeat: true
                            running: root.busy
                            onTriggered: goSymbol.rotation = (goSymbol.rotation + 13) % 360
                            onRunningChanged: if (!running) goSymbol.rotation = 0
                        }
                    }
                }
            }
        }
    }
}
