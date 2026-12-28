import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// A card over the control centre, the page dimmed behind it (a network's QR code, joining a hidden one), in the password
// prompt's look (PolkitContent): the icon on the accent's tint with a glow and a badge, what it's about over the title, a
// line under it, Esc, and what you put inside below (a PromptField last). `wrong` turns it all red, and shake() shakes
// it. A page shows one by setting its `card`. Esc or a click beside it: `closed`, once it has faded
FocusScope {
    id: root
    property string symbol
    property string badge // On the icon's corner (a lock). A cross while it's `wrong`
    property string about
    property string title
    property string line
    property bool wrong: false
    property color tint: wrong ? Appearance.colors.colError : Appearance.colors.colPrimary
    Behavior on tint { ColorAnimation { duration: 250 } }
    readonly property color inkOnTint: wrong ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    readonly property color wrongInk: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, 0.3) // Words, softer than the tint
    readonly property color fill: ColorUtils.transparentize(tint, 0.84)
    readonly property color rim: ColorUtils.transparentize(tint, 1 - 0.25 * (Appearance.m3colors.darkmode ? 0.75 : 0.45))
    default property alias contents: column.data
    signal closed()
    property bool open: false
    Component.onCompleted: open = true
    function close() {
        open = false;
        closing.start();
    }
    function shake() { shakeAnim.restart(); }
    Timer { id: closing; interval: Appearance.durations.quick; onTriggered: root.closed() }
    Keys.onEscapePressed: close()

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: root.open ? 0.6 : 0
        Behavior on opacity { NumberAnimation { duration: Appearance.durations.quick; easing.type: Easing.OutCubic } }
        MouseArea { // The page behind is out of reach
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.close()
            onWheel: event => event.accepted = true
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(440, root.width - 24)
        height: column.y + column.implicitHeight + 12
        radius: 28
        color: Appearance.colors.colLayer0
        border { width: 1; color: Appearance.ink(0.14) }
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.96
        transform: Translate { id: shift }
        Behavior on opacity { NumberAnimation { duration: Appearance.durations.quick; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Appearance.durations.normal; easing.type: Easing.OutCubic } }
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: shift; property: "x"; to: -14; duration: 50 }
            NumberAnimation { target: shift; property: "x"; to: 14; duration: 50 }
            NumberAnimation { target: shift; property: "x"; to: -7; duration: 40 }
            NumberAnimation { target: shift; property: "x"; to: 7; duration: 40 }
            NumberAnimation { target: shift; property: "x"; to: 0; duration: 30 }
        }
        MouseArea { anchors.fill: parent; hoverEnabled: true } // A click on the card isn't one beside it
        Halo {
            colour: root.tint
            strength: 0.24
            reach: 42
            centreX: disc.x + disc.width / 2
            centreY: disc.y + disc.height / 2
        }
        Rectangle {
            id: disc
            x: 18
            y: 18
            width: 56
            height: 56
            radius: 28
            color: root.fill
            border { width: 1; color: root.wrong ? root.tint : root.rim }
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.symbol
                iconSize: 27
                fill: 1
                color: root.tint
            }
            Rectangle {
                visible: root.wrong || root.badge !== ""
                x: parent.width - 18
                y: parent.height - 18
                width: 22
                height: 22
                radius: 11
                color: root.tint
                border { width: 2; color: Appearance.colors.colLayer0 }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.wrong ? "close" : root.badge
                    iconSize: 12
                    fill: 1
                    color: root.inkOnTint
                }
            }
        }
        ColumnLayout {
            anchors { left: disc.right; leftMargin: 14; right: escChip.left; rightMargin: 8; verticalCenter: disc.verticalCenter }
            spacing: 1
            StyledText {
                Layout.fillWidth: true
                text: root.about.toUpperCase()
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.DemiBold
                font.letterSpacing: 1
                color: ColorUtils.mix(Appearance.colors.colSubtext, root.tint, 0.6)
            }
            StyledText {
                Layout.fillWidth: true
                text: root.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Appearance.font.family.title
                font.weight: Font.Black
                font.pixelSize: Appearance.font.pixelSize.larger
                color: root.wrong ? root.wrongInk : Appearance.colors.colInk
            }
            StyledText {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.line
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.mix(Appearance.colors.colSubtext, root.tint, 0.5)
            }
        }
        RippleButton {
            id: escChip
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 18 }
            implicitWidth: 46
            implicitHeight: 30
            padding: 0
            horizontalPadding: 0
            buttonRadius: height / 2
            colBackground: Appearance.ink(0.04)
            colBackgroundHover: Appearance.ink(0.1)
            colRipple: Appearance.ink(0.16)
            focusPolicy: Qt.NoFocus
            onClicked: root.close()
            StyledToolTip { text: Translation.tr("Close") }
            contentItem: Item {
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: "transparent"
                    border { width: 1; color: Appearance.ink(0.12) }
                }
                StyledText {
                    anchors.centerIn: parent
                    text: "Esc"
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
        }
        ColumnLayout {
            id: column
            anchors { left: parent.left; right: parent.right; top: disc.bottom; topMargin: 16; leftMargin: 12; rightMargin: 12 }
            spacing: 14
        }
    }
}
