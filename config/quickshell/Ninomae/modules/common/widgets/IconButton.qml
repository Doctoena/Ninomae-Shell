import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * A button with just an icon (the sidebar's system buttons, Do not disturb, Settings' Close): a squircle on the
 * cards' surface as the quick toggles, solid accent while `toggled`, `tip` on hover. `round: true` makes it a
 * circle (Settings' Close). `size` sets it, the icon scales with it (or `iconSize`); `colSymbol` recolours the icon,
 * `filled` fills it (the sidebar's discs).
 */
RippleButton {
    id: root
    property string symbol
    property string tip: ""
    property real size: 36
    property bool round: false
    property bool filled: false // A filled icon, as on the sidebar's other discs (else only while toggled)
    property int iconSize: Math.round(size * 0.275) * 2 // Even, so it centres on whole pixels
    property color colSymbol: toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant
    implicitWidth: size
    implicitHeight: size
    buttonRadius: round ? size / 2 : size >= 36 ? Appearance.rounding.container : Appearance.rounding.segment
    colBackground: round ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.colors.colLayer2
    colBackgroundHover: round ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer2Hover
    colRipple: round ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer2Active
    padding: 0
    contentItem: Item { // The button sizes this; the icon sits in its middle at its own size
        MaterialSymbol {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.filled ? 0 : 1 // An outline glyph's line box sits it a pixel high; a filled one's is centred
            text: root.symbol
            iconSize: root.iconSize
            fill: root.toggled || root.filled ? 1 : 0
            color: root.colSymbol
        }
    }
    StyledToolTip {
        extraVisibleCondition: root.tip !== ""
        text: root.tip
    }
}
