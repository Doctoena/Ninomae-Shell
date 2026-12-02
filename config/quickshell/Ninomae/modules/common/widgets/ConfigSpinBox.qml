import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a number on a slider (W4a): the name and the line about it on the left, the thick capsule slider
 * (LitSlider) in the controls' column on the right with the value on it, which can be typed in. Give it
 * `option: "dock.height"` to read and write that option (times `factor`: 100 shows a 0–1 option as a percentage, 0.001 shows milliseconds as seconds), or bind `value` and
 * handle `onValueChanged` yourself. `suffix` is the unit, in the name: "Height (px)". It saves when you let go,
 * not at every step of a drag. (Named for the number box it used to be.)
 */
SettingsCard {
    id: root
    property string text: ""
    property string tooltip: ""
    property string description: ""
    property string option: ""
    property real factor: 1
    property string suffix: ""
    property real value: 0
    property real stepSize: 1
    property real from: 0
    property real to: 100
    property real controlWidth: 260 // The slider's: the controls' column. Narrower where rows sit two across
    readonly property int decimals: Math.max(0, (String(stepSize).split(".")[1] ?? "").length)
    verticalPadding: 12
    hoverable: true
    Binding {
        when: root.option !== ""
        target: root
        property: "value"
        value: Math.round((Config.get(root.option) ?? 0) * root.factor * 1000) / 1000
    }
    function commit() {
        if (root.option === "") return;
        Config.set(root.option, root.factor < 1 ? Math.round(root.value / root.factor) // 7 / 0.001 can be 6999.99…
            : root.value / root.factor);
    }
    content: RowLayout {
        Layout.fillWidth: true
        spacing: 14
        opacity: root.enabled ? 1 : 0.4
        RowText {
            text: root.suffix !== "" ? `${root.text} (${root.suffix})` : root.text
            description: root.description !== "" ? root.description : root.tooltip
            color: root.lit ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        }
        LitSlider { // In the controls' column: drag, click or type the figure on it
            id: slider
            Layout.fillWidth: false
            Layout.preferredWidth: root.controlWidth
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: 40
            factor: 1
            unit: ""
            from: root.from
            to: root.to
            stepSize: root.stepSize
            decimals: root.decimals
            wheelEnabled: false // The wheel scrolls the page: a slider under the pointer mustn't take it
            level: root.value
            onMoved: value => {
                root.value = value;
                if (!slider.pressed) root.commit(); // A click, or a typed figure: done
            }
            onPressedChanged: if (!pressed) root.commit() // The end of a drag
        }
    }
}
