import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets

/**
 * A Settings page: its cards in one column that stretches with the window (Appearance.pageColumnWidth), centred.
 */
StyledFlickable {
    id: root
    // In a glass window (Settings): pages read this for their own pieces (soft cards, glass fields)
    readonly property bool glass: QsWindow.window?.glass ?? Window.window?.glass ?? false
    property real margin: 20
    property real bottomContentPadding: 24
    default property alias contentData: contentColumn.data
    readonly property alias column: contentColumn // All of the page, for snapshots (settings.qml)

    clip: true
    contentHeight: contentColumn.implicitHeight + margin + bottomContentPadding
    implicitWidth: contentColumn.implicitWidth + margin * 2

    ColumnLayout {
        id: contentColumn
        y: root.margin
        x: (root.width - width) / 2
        width: Appearance.pageColumnWidth(root.width - root.margin * 2)
        spacing: 14
    }
}
