import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
/**
 * A row of choices (W4a): one glass capsule split into segments, the chosen one lit; when they wrap onto more lines,
 * each a capsule of its own. `option: "bar.cornerStyle"` reads and writes that option, with each entry's value as
 * the option's own. `minimumWidth` stretches the segments to fill it (a settings row's control column).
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
    signal selected(var newValue)
    // More than one line: separate capsules (a segmented capsule only reads on one line)
    property bool wraps: false
    function checkWraps() {
        const items = [];
        for (let i = 0; i < flow.children.length; i++) if (flow.children[i].isChoice) items.push(flow.children[i].y);
        root.wraps = items.length > 1 && items.some(y => y !== items[0]);
    }
    // On one line: the choices side by side in the capsule (a Flow's own implicit width follows its set width)
    readonly property real naturalWidth: {
        let w = 6;
        for (let i = 0; i < flow.children.length; i++) if (flow.children[i].isChoice) w += flow.children[i].implicitWidth;
        return w;
    }
    implicitWidth: Math.max(minimumWidth, naturalWidth)
    implicitHeight: flow.implicitHeight

    Rectangle { // The capsule, while they're on one line
        visible: !root.wraps
        anchors.fill: parent
        radius: height / 2
        color: Appearance.ink(0.04)
        border { width: 1; color: Appearance.ink(0.1) }
    }
    Flow {
        id: flow
        width: parent.width
        padding: root.wraps ? 0 : 3
        spacing: root.wraps ? 6 : 0
        readonly property real cellMin: root.options.length > 0 ? (root.minimumWidth - 6) / root.options.length : 0
        Repeater {
            model: root.options
            delegate: SelectionGroupButton {
                required property var modelData
                required property int index
                readonly property bool isChoice: true
                segmented: !root.wraps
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
