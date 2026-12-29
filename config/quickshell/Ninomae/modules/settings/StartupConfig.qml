pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings → Startup: the apps that start when you log in (services/StartupApps.qml), then a row to add one
ContentPage {
    id: page
    readonly property var apps: StartupApps.apps
    property string opened: "" // The app whose row is open
    property bool searching: false // "Another app": the search for one
    property var newTarget: null // What it has found (KeybindTarget's)
    function choose(target, typed) { page.newTarget = target ? Object.assign({}, target, { typed: typed }) : null; } // For KeybindTarget
    function add(id) {
        StartupApps.add(id);
        page.opened = id;
        page.searching = false;
        page.newTarget = null;
    }
    Component.onCompleted: StartupApps.watching = true
    Component.onDestruction: StartupApps.watching = false

    component Heading: RowLayout {
        id: heading
        property string text
        property string side
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 8
        Layout.topMargin: 6
        StyledText {
            Layout.fillWidth: true
            text: heading.text
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            text: heading.side
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }
    component AddTile: Rectangle {
        id: tile
        property string app: ""
        property string label
        property bool first: false
        property bool last: false
        signal clicked()
        Layout.fillWidth: true
        implicitWidth: 0
        implicitHeight: 58
        topLeftRadius: first ? 22 : 6
        bottomLeftRadius: topLeftRadius
        topRightRadius: last ? 22 : 6
        bottomRightRadius: topRightRadius
        color: Appearance.ink(tileArea.containsMouse ? 0.1 : 0.065)
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea { id: tileArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            spacing: 10
            KeybindIcon {
                size: tile.app !== "" ? 28 : 24
                symbol: page.searching ? "close" : "search"
                picture: tile.app !== "" ? KeybindInfo.appIcon(tile.app) : ""
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.label
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            Rectangle {
                visible: tile.app !== ""
                implicitWidth: 24
                implicitHeight: 24
                radius: 12
                color: Appearance.colors.colPrimary
                MaterialSymbol { anchors.centerIn: parent; text: "add"; iconSize: 17; color: Appearance.colors.colOnPrimary }
            }
        }
    }

    Heading {
        visible: page.apps.length > 0
        text: Translation.tr("Starts when you log in")
        side: Translation.tr("%1 of %2 on").arg(page.apps.filter(a => a.on).length).arg(page.apps.length)
    }
    ColumnLayout {
        visible: page.apps.length > 0
        Layout.fillWidth: true
        Layout.topMargin: -6
        spacing: 3
        Repeater {
            model: ScriptModel { values: page.apps.map(a => a.id) } // By id: a row stays itself as what it says changes
            StartupRow {
                required property string modelData
                required property int index
                app: page.apps.find(a => a.id === modelData) ?? { id: modelData, on: false, how: "window", workspace: 1, offered: false, installed: true, tray: false, running: false, went: "" }
                first: index === 0
                last: index === page.apps.length - 1
                open: page.opened === modelData
                onClicked: page.opened = open ? "" : modelData
            }
        }
    }

    Heading {
        text: Translation.tr("Add an app")
        side: Translation.tr("The ones you open most")
    }
    RowLayout {
        id: suggestions
        Layout.fillWidth: true
        Layout.topMargin: -6
        spacing: 3
        uniformCellSizes: true
        readonly property var most: Array.from(AppSearch.list).filter(e => !e.noDisplay && AppSearch.usageScore(e) > 0 && !page.apps.some(a => a.id === e.id))
            .map(e => ({ entry: e, score: AppSearch.usageScore(e) })).sort((a, b) => b.score - a.score).slice(0, width >= 760 ? 3 : 2).map(a => a.entry)
        Repeater {
            model: ScriptModel { values: suggestions.most }
            AddTile {
                required property var modelData
                required property int index
                app: modelData.id
                label: modelData.name
                first: index === 0
                onClicked: page.add(modelData.id)
            }
        }
        AddTile {
            label: page.searching ? Translation.tr("Never mind") : Translation.tr("Another app")
            first: suggestions.most.length === 0
            last: true
            onClicked: {
                page.searching = !page.searching;
                page.newTarget = null;
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        active: page.searching
        visible: active
        sourceComponent: ColumnLayout {
            spacing: 12
            KeybindTarget {
                Layout.fillWidth: true
                owner: page
                sites: false
                commands: false
            }
            RippleButtonWithIcon {
                enabled: page.newTarget?.kind === "app"
                opacity: enabled ? 1 : Appearance.fadeOff
                materialIcon: "add"
                mainText: enabled ? Translation.tr("Add %1").arg(page.newTarget.name) : Translation.tr("Add it")
                onClicked: page.add(page.newTarget.app)
            }
        }
    }
    RowLayout {
        Layout.leftMargin: 8
        spacing: 8
        MaterialSymbol { text: "lock"; iconSize: 15; fill: 1; color: Appearance.colors.colSubtextGlass }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Translation.tr("Easy Effects always starts too. The shell needs it for your sound and mic")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
    }
}
