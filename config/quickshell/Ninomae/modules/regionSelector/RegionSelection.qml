import QtQuick
// The selector's choices, read as RegionSelection.Kind.Shot and so on. Kept apart from the window (SelectionWindow):
// enums declared in a file whose root is a PanelWindow can't be read from outside it
Item {
    // What letting go does when opened for one thing (Search, Text, Markup from their keys)
    enum SnipAction { Copy, Edit, Search, CharRecognition }
    enum SelectionMode { RectCorners, Circle, Window, Screen }
    enum Kind { Shot, Record, Colour }
}
