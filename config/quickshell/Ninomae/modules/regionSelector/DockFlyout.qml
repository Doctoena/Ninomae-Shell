import QtQuick

// Choices beside the dock's button they belong to (`from`): over the dock, or under it when it's at the top
Panel {
    id: root
    required property var dock // The Dock
    required property string name
    required property Item from
    parent: dock
    visible: dock.flyout === name
    // Worked out as it opens: mapToItem alone isn't followed
    x: visible ? from.mapToItem(dock, 0, 0).x + from.width / 2 - width / 2 : 0
    y: dock.atTop ? dock.height + 10 : -height - 10
    padding: 6
    spacing: 0
    blocking: true
}
