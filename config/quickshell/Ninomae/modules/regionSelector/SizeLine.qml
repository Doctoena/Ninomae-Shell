import qs.modules.common
import QtQuick

// A drawing size, shown as a slanted line that thick (a dot would look like one more ink)
Rectangle {
    anchors.centerIn: parent
    width: 18
    radius: height / 2
    rotation: -40
    antialiasing: true
    color: Appearance.colors.colInk
}
