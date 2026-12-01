import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick

/**
 * The colours a player takes from its cover (the bar's player, the media drawer): the cover's most vivid colour
 * (IconColours), and from it a light accent, a soft line colour and surfaces mixed
 * towards it. A cover with no colour of its own (black and white, grey) or none leaves everything as the shell's
 * own: neutral surfaces and the accent, not surfaces washed in the accent. So does turning the colours off
 * (Settings → Bar, media.coverColours).
 */
QtObject {
    id: root
    property string cover: "" // The cover's file
    property bool overDark: false // On a dark card whatever the theme (the media drawer)
    readonly property bool dark: overDark || Appearance.m3colors.darkmode
    readonly property bool enabled: Config.options.media.coverColours
    onCoverChanged: if (enabled) IconColours.request(cover)
    onEnabledChanged: if (enabled) IconColours.request(cover)
    Component.onCompleted: if (enabled) IconColours.request(cover)

    readonly property bool vivid: enabled && IconColours.hasColour(cover)
    readonly property color source: vivid ? IconColours.colourFor(cover) : Appearance.colors.colPrimary
    readonly property real hue: Math.max(0, source.hslHue)
    readonly property real saturation: Math.min(source.hslSaturation, 0.85)
    // Light, for buttons and fills on dark; dark on a light theme, so they read there
    readonly property color accent: vivid ? Qt.hsla(hue, saturation, dark ? 0.8 : 0.25, 1) : overDark ? Appearance.colors.colArtAccent : Appearance.colors.colPrimary
    readonly property color subtext: vivid ? Qt.hsla(hue, Math.min(saturation, dark ? 0.3 : 0.4), dark ? 0.8 : 0.32, 1)
        : overDark && !Appearance.m3colors.darkmode ? ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
        : Appearance.colors.colSubtextOverArt
    // A surface leaning towards the cover (`amount` of its colour in `base`), or just `base` without one
    function surface(base, amount) { return vivid ? ColorUtils.mix(base, root.source, 1 - amount) : base; }
}
