import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A row's action as a piece: its icon and word in the accent, or red for one that removes something (`danger`:
// Forget). Links side by side join (2 px apart), round only at the ends of the ones showing
RippleButton {
    id: root
    // The showing links beside it in its row: round on a side with none
    function linkBeside(step) {
        const s = parent?.children ?? [];
        let i = -1;
        for (let k = 0; k < s.length; k++) if (s[k] === root) { i = k; break; }
        for (let k = i + step; k >= 0 && k < s.length; k += step) if (s[k].visible && s[k].isLink) return true;
        return false;
    }
    readonly property bool isLink: true
    property bool joinLeft: linkBeside(-1)
    property bool joinRight: linkBeside(1)
    property string symbol
    property string label
    property bool danger: false
    readonly property color tone: danger ? Appearance.colors.colError : Appearance.colors.colPrimary
    implicitHeight: 32
    horizontalPadding: 12
    buttonRadius: 16
    buttonRadiusLeft: joinLeft ? 4 : 16
    buttonRadiusRight: joinRight ? 4 : 16
    colBackground: Appearance.ink(0.07)
    colBackgroundHover: Appearance.ink(0.11)
    colRipple: Appearance.ink(0.12)
    opacity: enabled ? 1 : Appearance.fadeOff
    contentItem: Row {
        spacing: 6
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.symbol
            iconSize: 17
            color: root.tone
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== "" // An icon by itself
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: root.tone
        }
    }
}
