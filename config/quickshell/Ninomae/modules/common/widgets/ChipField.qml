import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls.Basic
import Quickshell
/**
 * A settings row's text box: at rest a lit chip like a slider's value chip, an `icon` for what goes in and a
 * pencil for typing in. Typing, the chip brightens a little, with a fine accent rim and the switch's glow round it.
 * One line: Enter or Escape finishes (what's typed is applied as it changes, as before). In an `insetLists` window, the
 * controls' capsule instead (InsetCapsule), 32 px as a CapsuleSlider. `well`: a page's own search box (Keybinds, Windows),
 * a round well as the header's search, as tall as the capsule buttons beside it, its rim lit while you type.
 *   SettingRow { text: "City"; ChipField { icon: "location_on"; text: …; onTextChanged: … } }
 */
TextField {
    id: root
    property string icon: ""
    property bool pencil: true // The pencil at the end (a time chip is too small for it)
    property bool well: false
    readonly property bool typing: activeFocus
    readonly property bool inset: (QsWindow.window?.glass ?? Window.window?.glass ?? false)
        && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    implicitHeight: well ? 38 : inset ? 32 : 36
    leftPadding: icon !== "" ? (well ? 40 : 36) : 14
    rightPadding: typing || !pencil ? 14 : 34
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    renderType: Text.QtRendering // Not NativeRendering: small text looked uneven
    color: Appearance.colors.colOnLayer1
    selectedTextColor: Appearance.colors.colOnSecondaryContainer
    selectionColor: Appearance.colors.colSecondaryContainer
    placeholderTextColor: Appearance.colors.colSubtext
    clip: true
    font {
        family: Appearance.font.family.main
        pixelSize: 14
        weight: root.well ? Font.Normal : Font.DemiBold // A search reads as the header's
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }
    onAccepted: focus = false
    Keys.onEscapePressed: focus = false
    HoverHandler { id: hover; cursorShape: Qt.IBeamCursor }
    background: Item {
        GlassWell {
            visible: root.well
            topLight: false
            anchors.fill: parent
            radius: height / 2
            border.color: root.typing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45)
                : ColorUtils.transparentize(Appearance.colors.colInk, hover.hovered ? 0.8 : 0.9)
        }
        InsetCapsule {
            visible: root.inset && !root.well
            anchors.fill: parent
            hovered: hover.hovered
            active: root.typing
        }
        Rectangle { // The switch's glow, typing
            visible: !root.inset && !root.well
            anchors { fill: parent; margins: -3 }
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
            opacity: root.typing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        LitCapsule {
            visible: !root.inset && !root.well
            anchors.fill: parent
            strength: root.typing ? 1.3 : hover.hovered ? 1.05 : 0.75
            Behavior on strength { NumberAnimation { duration: 120 } }
        }
        Rectangle { // The rim, typing
            visible: !root.inset && !root.well
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.3) }
            opacity: root.typing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }
    MaterialSymbol { // What goes in
        visible: root.icon !== ""
        anchors { left: parent.left; leftMargin: root.well ? 14 : 12; verticalCenter: parent.verticalCenter }
        text: root.icon
        iconSize: 17
        fill: root.typing ? 1 : 0
        color: root.typing ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
    MaterialSymbol { // It's typed in
        visible: root.pencil && !root.typing
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        text: "edit"
        iconSize: 15
        color: hover.hovered ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
}
