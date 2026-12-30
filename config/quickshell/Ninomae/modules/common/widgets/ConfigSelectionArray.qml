import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import Quickshell
/**
 * A row of choices: one glass capsule split into segments, the chosen one lit; when they wrap onto more lines,
 * each a capsule of its own. `option: "bar.cornerStyle"` reads and writes that option, with each entry's value as
 * the option's own. `minimumWidth` stretches the segments to fill it (a settings row's control column).
 * `fitWidth` sets its width outright and keeps it on one line: short of room, the segments draw in, then the capsule
 * scrolls, the chosen one kept in view (the control centre's rows, in a narrow window).
 */
Item {
    id: root
    Layout.fillWidth: true
    property list<var> options: [
        { "displayName": "Option 1", "icon": "check", "value": 1 },
        { "displayName": "Option 2", "icon": "close", "value": 2 },
    ]
    property string option: ""
    property var currentValue: option !== "" ? Config.get(option) : null
    property real minimumWidth: 0
    property real fitWidth: -1
    readonly property bool oneLine: fitWidth >= 0
    signal selected(var newValue)
    // A `insetLists` window (Settings, the control centre): joined pieces 2 px apart, no capsule round them
    readonly property bool pieces: (QsWindow.window?.glass ?? Window.window?.glass ?? false) && (QsWindow.window?.insetLists ?? Window.window?.insetLists ?? false)
    readonly property real gaps: pieces ? 2 * Math.max(0, options.length - 1) : 6
    property bool stretch: false // Pieces on one line: across the whole width (a strip of its own), not at the end
    function choices() {
        const items = [];
        for (let i = 0; i < flow.children.length; i++) if (flow.children[i].isChoice) items.push(flow.children[i]);
        return items;
    }
    // More than one line: separate capsules (a segmented capsule only reads on one line). From the widths, not from
    // where the choices ended up: separate capsules need more room, so a row that wrapped while loading stayed wrapped
    readonly property real capsulePadding: pieces ? 0 : 3
    readonly property bool wraps: !oneLine && options.length > 1 && width > 0
        && width < Math.max(minimumWidth, labelsWidth + 2 * segmentPadding * options.length + 2 * capsulePadding + (pieces ? gaps : 0)) - 0.5
    // The labels alone, and the padding each side of them: 14, drawn in (to 2) when the row is short of room
    readonly property real labelsWidth: choices().reduce((w, c) => w + c.labelWidth, 0)
    // Pieces on one line: only as wide as their words need, at the end of the row (a narrow row draws them in)
    readonly property real segmentPadding: !oneLine || options.length === 0 ? 14
        : Math.max(2, Math.min(pieces && !stretch ? 11 : 14, (fitWidth - gaps - labelsWidth) / (2 * options.length) - 0.01))
    // On one line: the choices side by side in the capsule (a Flow's own implicit width follows its set width)
    readonly property real naturalWidth: choices().reduce((w, c) => w + c.implicitWidth, gaps)
    // Unstretched (each choice's own label and padding): what a section's rows match their widths to
    readonly property real tightWidth: choices().reduce((w, c) => w + c.labelWidth + 2 * c.horizontalPadding, gaps) + 2 * capsulePadding
    implicitWidth: oneLine ? fitWidth : Math.max(minimumWidth, naturalWidth)
    readonly property real endOffset: pieces && oneLine && !stretch && !overflows ? width - naturalWidth : 0 // Pieces: at the end
    implicitHeight: flow.implicitHeight
    readonly property bool overflows: oneLine && naturalWidth > width + 0.5

    // How wide to make the choices at least so they fill `room` exactly: one that needs more than its even share keeps
    // what it needs, and the others split the rest (equal shares made that row wider than the others in its section)
    function shareOut(room) {
        const needs = choices().map(c => c.labelWidth + 2 * segmentPadding).sort((a, b) => b - a);
        let left = needs.length;
        for (const need of needs) {
            if (need <= room / left) break;
            room -= need;
            if (--left === 0) return 0;
        }
        return left > 0 ? Math.max(0, room / left - 0.01) : 0;
    }

    // The chosen one into view, when the capsule scrolls
    function reveal(animate) {
        if (!overflows) { strip.contentX = 0; return; }
        const chosen = choices().find(c => c.toggled);
        if (!chosen) return;
        const x = Math.max(0, Math.min(strip.contentWidth - strip.width, chosen.x + chosen.width / 2 - strip.width / 2));
        if (animate) { slide.to = x; slide.restart(); } else strip.contentX = x;
    }
    onCurrentValueChanged: Qt.callLater(reveal, true)
    onOverflowsChanged: Qt.callLater(reveal, false)
    onWidthChanged: if (overflows) Qt.callLater(reveal, false)

    Rectangle { // The capsule, while they're on one line
        visible: !root.wraps && !root.pieces
        anchors.fill: parent
        radius: height / 2
        color: Appearance.ink(0.04)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    Flickable {
        id: strip
        anchors.fill: parent
        anchors.leftMargin: root.endOffset
        contentWidth: flow.width
        contentHeight: flow.height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: root.overflows
        // Scrolling: the segments cut off at the capsule's round ends
        layer.enabled: root.overflows
        layer.effect: RoundedMask { radius: strip.height / 2 }
        NumberAnimation on contentX {
            id: slide
            running: false
            duration: 220
            easing.type: Easing.OutCubic
        }
        WheelHandler { // The wheel scrolls it sideways (only while it scrolls, else the page's)
            enabled: root.overflows
            onWheel: event => {
                const d = event.angleDelta.x !== 0 ? -event.angleDelta.x : -event.angleDelta.y;
                slide.stop();
                strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX + d / 2));
            }
        }
        Flow {
            id: flow
            width: root.oneLine ? Math.max(root.width, root.naturalWidth) : root.width
            padding: root.wraps ? 0 : root.capsulePadding
            spacing: root.wraps ? 6 : root.pieces ? 2 : 0
            readonly property real cellMin: root.options.length > 0 && !(root.pieces && root.oneLine && !root.stretch)
                ? root.shareOut((root.oneLine ? root.fitWidth : root.minimumWidth) - root.gaps) : 0
            Repeater {
                model: root.options
                delegate: SelectionGroupButton {
                    required property var modelData
                    required property int index
                    readonly property bool isChoice: true
                    readonly property real labelWidth: contentItem.implicitWidth
                    segmented: !root.wraps
                    piece: root.pieces && !root.wraps
                    first: index === 0
                    last: index === root.options.length - 1
                    horizontalPadding: root.segmentPadding
                    minWidth: flow.cellMin
                    buttonIcon: modelData.icon || ""
                    buttonText: modelData.displayName
                    toggled: root.currentValue == modelData.value
                    StyledToolTip { // An option's `tip`: what it does, on hover
                        text: modelData.tip ?? ""
                        extraVisibleCondition: text !== ""
                    }
                    onClicked: {
                        if (root.option !== "") Config.set(root.option, modelData.value);
                        root.selected(modelData.value);
                    }
                }
            }
        }
    }
}
