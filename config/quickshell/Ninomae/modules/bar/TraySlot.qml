import qs.modules.common
import QtQuick

// A place in the tray's row, sliding open and shut, with the gap to the next
Item {
    property bool shown: false
    width: shown ? 26 : 0
    height: 30
    visible: width > 0
    clip: true
    Behavior on width { animation: Appearance.animation.elementSettle.numberAnimation.createObject(this) }
}
