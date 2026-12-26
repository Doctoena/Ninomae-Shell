import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

/**
 * An action on a capture's picture: a dark piece, the ones in a row joined 2 px apart into one capsule, round only
 * at its ends. `lit`: on (trimming), the piece tinted in the accent. `danger`: Trash, its icon red, solid red once
 * `armed`. Doesn't take the keys (the page keeps them). Names itself on hover.
 */
RippleButton {
    id: pb
    readonly property bool isPiece: true // For the row's ends (PictureChip too)
    property string iconName
    property string tip
    property bool lit: false
    property bool danger: false
    property bool armed: false
    readonly property var _shown: parent ? Array.from(parent.children).filter(c => c.isPiece && c.visible) : []
    readonly property color _dark: Qt.rgba(0.1, 0.1, 0.12, 0.62) // A dark grey: still a piece on a black frame
    width: 40; height: 36
    padding: 0; horizontalPadding: 0
    buttonRadius: 5
    buttonRadiusLeft: _shown[0] === pb ? height / 2 : 5
    buttonRadiusRight: _shown[_shown.length - 1] === pb ? height / 2 : 5
    opacity: enabled ? 1 : Appearance.fadeOff
    colBackground: armed ? Appearance.colors.colError : lit ? ColorUtils.mix(Appearance.colors.colPrimary, _dark, 0.3) : _dark
    colBackgroundHover: armed ? Appearance.colors.colError
        : lit ? ColorUtils.mix(Appearance.colors.colPrimary, _dark, 0.4)
        : danger ? ColorUtils.mix(Appearance.colors.colError, _dark, 0.3) : Qt.rgba(0.16, 0.16, 0.19, 0.75)
    colRipple: Qt.rgba(1, 1, 1, 0.2)
    focusPolicy: Qt.NoFocus
    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: pb.iconName
            iconSize: 17
            fill: pb.lit ? 1 : 0
            color: pb.armed ? Appearance.colors.colOnError : pb.lit ? Appearance.colors.colArtAccent : pb.danger ? Appearance.colors.colArtError : "white"
        }
    }
    StyledToolTip { text: pb.tip }
}
