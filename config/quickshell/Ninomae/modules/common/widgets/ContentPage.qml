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
    // Room over the cards for the window's header, which gives it back as the page scrolls (settings.qml)
    readonly property real headerRoom: Window.window?.headerRoom ?? 0
    // The section you're in: the last one whose name has scrolled out of view, "" at the top
    property string section: ""
    function findSection() {
        let now = "";
        const look = (item, deep) => {
            for (const child of item.children) {
                if (!child.visible || child.height <= 0) continue;
                if (child instanceof ContentSection) {
                    if (child.title !== "" && child.mapToItem(root.contentItem, 0, 0).y + 14 < root.contentY) now = child.title;
                } else if (deep > 0) look(child, deep - 1); // In a pair, or a Loader
            }
        };
        if (contentY > 0) look(contentColumn, 3);
        root.section = now;
    }
    onContentYChanged: if (headerRoom > 0) findSection() // Only a header that draws in names it

    clip: true
    contentHeight: {
        const all = contentColumn.implicitHeight + margin + headerRoom + bottomContentPadding;
        return all > height ? Math.max(all, height + headerRoom) : all; // Scrolls at all: far enough for the header to draw in
    }
    implicitWidth: contentColumn.implicitWidth + margin * 2

    ColumnLayout {
        id: contentColumn
        y: root.margin + root.headerRoom
        x: (root.width - width) / 2
        width: Appearance.pageColumnWidth(root.width - root.margin * 2)
        spacing: 14
    }
}
