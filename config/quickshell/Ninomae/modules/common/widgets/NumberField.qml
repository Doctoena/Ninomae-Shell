import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell

/**
 * A number you can type, in a small box (a slider row's value, top right). Shows `value`; Enter or clicking
 * away keeps what you typed, kept between `from` and `to` (either way round) with `decimals` places, and calls
 * accepted(newValue). Esc puts the old value back, Up and Down step it by `stepSize`. A click selects it all, so
 * typing replaces it.
 */
Rectangle {
    id: root
    // In a glass window (`glass: true`: Settings, the control centre): Appearance's colWindowGlass* shades
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    property real value: 0
    property real from: 0
    property real to: 100
    property int decimals: 0
    property real stepSize: 1
    // Plain (the control centre, Settings): the number big on the card with its `unit` after, a box only while
    // pointed at or typed in
    property bool plain: false
    property string unit: ""
    property int textSize: plain ? 20 : Appearance.font.pixelSize.small
    property bool boxless: false // No box at all: what it sits in shows pointing and typing (Settings' value chip)
    property color textColor: Appearance.colors.colOnLayer1
    property int textWeight: Font.Medium
    property bool tabular: false // Every digit as wide: the number keeps its width as it changes
    readonly property bool hovered: boxHover.hovered
    function edit() { input.forceActiveFocus(); } // Start typing (it selects it all)
    property bool onFill: false // On a slider's fill (LitSlider's copy of its figure): the text in fillInk, to read
    property color fillInk: Appearance.colors.colOnPrimary // The text's colour on that fill
    readonly property bool typing: input.activeFocus
    signal accepted(real newValue)
    readonly property string shown: value.toFixed(decimals)
    implicitWidth: plain ? Math.max(36, input.contentWidth + (unitLabel.visible ? unitLabel.implicitWidth + 3 : 0) + 16)
        : Math.max(52, input.contentWidth + 22)
    implicitHeight: 30
    radius: Appearance.rounding.chip
    color: boxless ? "transparent"
        : input.activeFocus ? Appearance.m3colors.m3surfaceContainerHighest
        : plain ? (boxHover.hovered ? (glass ? Appearance.colors.colLayer4Hover : Appearance.m3colors.m3surfaceContainerHigh) : "transparent")
        : glass ? (boxHover.hovered ? Appearance.colors.colWellRowActive : Appearance.colors.colWellRowHover)
        : boxHover.hovered ? Appearance.m3colors.m3surfaceContainerHigh : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.4)
    border.width: input.activeFocus && !boxless ? 2 : 0
    border.color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.45)
    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    HoverHandler { id: boxHover; cursorShape: Qt.IBeamCursor }
    GlassFinish { // A box (not plain) on glass: lifted like the buttons
        visible: root.glass && !root.plain && !input.activeFocus
        radius: root.radius
        hovered: boxHover.hovered
    }

    // Between from and to, with `decimals` places
    function clamp(n) {
        const low = Math.min(root.from, root.to), high = Math.max(root.from, root.to);
        return Number(Math.max(low, Math.min(high, n)).toFixed(root.decimals));
    }
    function keep() {
        const typed = parseFloat(input.text.replace(",", "."));
        if (isNaN(typed)) { input.text = root.shown; return; }
        const kept = root.clamp(typed);
        input.text = kept.toFixed(root.decimals);
        if (kept !== root.value) root.accepted(kept);
    }
    function step(direction) {
        const typed = parseFloat(input.text.replace(",", "."));
        const kept = root.clamp((isNaN(typed) ? root.value : typed) + direction * root.stepSize);
        input.text = kept.toFixed(root.decimals);
        input.selectAll();
        if (kept !== root.value) root.accepted(kept);
    }

    MouseArea { // Beside the digits: starts typing too
        anchors.fill: parent
        enabled: !root.boxless // What it sits in takes those clicks
        cursorShape: Qt.IBeamCursor
        onPressed: root.edit()
    }
    StyledTextInput {
        id: input
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: unitLabel.visible ? -(unitLabel.implicitWidth + 3) / 2 : 0
        width: root.plain ? Math.max(8, contentWidth + 2) : parent.width - 16
        horizontalAlignment: TextInput.AlignHCenter
        text: root.shown
        // As StyledText shows plain numbers: Rubik, without Roboto Flex's axes or full hinting (those made it odd)
        font.family: Appearance.font.family.numbers
        font.variableAxes: Appearance.font.numbersAxes(root.textWeight, root.textSize)
        font.hintingPreference: Font.PreferDefaultHinting
        font.features: root.tabular ? { "tnum": 1 } : {}
        font.pixelSize: root.textSize
        color: root.onFill ? root.fillInk : root.textColor
        selectByMouse: true
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        validator: RegularExpressionValidator { regularExpression: /^-?\d*[.,]?\d*$/ }
        onActiveFocusChanged: if (activeFocus) selectAll(); else root.keep()
        function done(event) { root.keep(); focus = false; event.accepted = true; }
        // Not onAccepted: the key would go on to the window, whose Enter may do something else (the recorder's Start)
        Keys.onReturnPressed: event => done(event)
        Keys.onEnterPressed: event => done(event)
        Keys.onEscapePressed: event => { text = root.shown; focus = false; event.accepted = true; }
        Keys.onUpPressed: event => { root.step(1); event.accepted = true; }
        Keys.onDownPressed: event => { root.step(-1); event.accepted = true; }
        Connections { // A change from the slider (or the option) shows, unless you're typing
            target: root
            function onShownChanged() { if (!input.activeFocus) input.text = root.shown; }
        }
    }
    StyledText { // The unit, small after the number
        id: unitLabel
        visible: root.plain && root.unit !== ""
        anchors { left: input.right; leftMargin: 3; baseline: input.baseline }
        text: root.unit
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: root.onFill ? ColorUtils.transparentize(root.fillInk, 0.3) : root.glass ? Appearance.colors.colSubtextGlass : Appearance.colors.colSubtext
    }
}
