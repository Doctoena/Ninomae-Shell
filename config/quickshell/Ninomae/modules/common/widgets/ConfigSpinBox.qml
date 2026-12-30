import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts

/**
 * A settings row with a number on a slider: the name and the line about it on the left, the joined slider and figure
 * (CapsuleSlider) in the controls' column on the right, where the figure can be typed in too. Give it
 * `option: "dock.height"` to read and write that option (times `factor`: 100 shows a 0–1 option as a percentage, 0.001
 * shows milliseconds as seconds), or bind `value` and handle `onValueChanged` yourself. `suffix` is the unit, after the
 * figure ("7 px"). It saves when you let go, not at every step of a drag. (Named for the number box it used to be.)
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
    property real controlWidth: 260 // The slider and its chip: the controls' column. Narrower where rows sit two across
    readonly property int decimals: Math.max(0, (String(stepSize).split(".")[1] ?? "").length)
    verticalPadding: 9 // As tall as the other rows, and ending where they do
    rightPadding: 12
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
        opacity: root.enabled ? 1 : Appearance.fadeOff
        RowText {
            text: root.text
            description: root.description !== "" ? root.description : root.tooltip
            color: Appearance.colors.colOnLayer1
        }
        RowLayout { // In the controls' column
            Layout.fillWidth: false
            Layout.preferredWidth: root.controlWidth
            Layout.minimumWidth: root.controlWidth // Never squeezed out by the name (it wraps instead)
            Layout.alignment: Qt.AlignVCenter
            spacing: 8
            CapsuleSlider {
                id: slider
                level: root.value
                from: root.from
                to: root.to
                stepSize: root.stepSize
                unit: root.suffix
                figureWidth: root.suffix === "" ? 48 : 78 // A plain count needs less
                decimals: root.decimals
                onMoved: value => {
                    root.value = value;
                    if (!slider.pressed) root.commit();
                }
                onPressedChanged: if (!pressed) root.commit()
                onAccepted: figure => { root.value = figure; root.commit(); }
            }
        }
    }
}
