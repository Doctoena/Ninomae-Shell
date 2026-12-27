import QtQuick
import qs.modules.common
Image {
    asynchronous: true
    retainWhileLoading: true
    visible: opacity > 0
    opacity: (status === Image.Ready) ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: Appearance.durations.quick; easing.type: Easing.OutCubic }
    }
}
