import QtQuick

// Makes a whole card open the `bare` drop-down on it (Launch options). The press that closes the menu doesn't open it again
MouseArea {
    required property var menu // The StyledComboBox
    property bool wasOpen: false
    anchors.fill: parent
    onPressed: wasOpen = menu.open
    onClicked: if (menu.visible && !wasOpen) menu.popup.open()
}
