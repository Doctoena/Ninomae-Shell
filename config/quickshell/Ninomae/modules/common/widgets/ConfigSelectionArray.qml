import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
/**
 * A row of choices (W4a): one glass capsule split into segments, the chosen one lit; when they wrap onto more lines,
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
    function choices() {
        const items = [];
        for (let i = 0; i < flow.children.length; i++) if (flow.children[i].isChoice) items.push(flow.children[i]);
        return items;
    }
    // More than one line: separate capsules (a segmented capsule only reads on one line)
    property bool wraps: false
    function checkWraps() {
        if (root.oneLine) return;
        const ys = choices().map(c => c.y);
        root.wraps = ys.length > 1 && ys.some(y => y !== ys[0]);
    }
    // The labels alone, and the padding each side of them: 14, drawn in (to 2) when the row is short of room
    readonly property real labelsWidth: choices().reduce((w, c) => w + c.labelWidth, 0)
    readonly property real segmentPadding: !oneLine || options.length === 0 ? 14
        : Math.max(2, Math.min(14, (fitWidth - 6 - labelsWidth) / (2 * options.length) - 0.01))
    // On one line: the choices side by side in the capsule (a Flow's own implicit width follows its set width)
    readonly property real naturalWidth: choices().reduce((w, c) => w + c.implicitWidth, 6)
    implicitWidth: oneLine ? fitWidth : Math.max(minimumWidth, naturalWidth)
    implicitHeight: flow.implicitHeight
    readonly property bool overflows: oneLine && naturalWidth > width + 0.5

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
        visible: !root.wraps
        anchors.fill: parent
        radius: height / 2
        color: Appearance.ink(0.04)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    Flickable {
        id: strip
        anchors.fill: parent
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
            padding: root.wraps ? 0 : 3
            spacing: root.wraps ? 6 : 0
            readonly property real cellMin: root.options.length > 0
                ? ((root.oneLine ? root.fitWidth : root.minimumWidth) - 6) / root.options.length : 0
            Repeater {
                model: root.options
                delegate: SelectionGroupButton {
                    required property var modelData
                    required property int index
                    readonly property bool isChoice: true
                    readonly property real labelWidth: contentItem.implicitWidth
                    segmented: !root.wraps
                    horizontalPadding: root.segmentPadding
                    minWidth: flow.cellMin
                    onYChanged: Qt.callLater(root.checkWraps)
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
