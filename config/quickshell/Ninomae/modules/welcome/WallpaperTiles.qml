import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// The wallpapers in ~/Pictures/Wallpapers as tiles, two across, and Browse at the end. A click applies one
// through switchwall.sh, which makes the colours from it too
GridLayout {
    id: root
    columns: 2
    columnSpacing: 10
    rowSpacing: 10
    uniformCellWidths: true
    readonly property string folder: `${FileUtils.trimFileProtocol(Directories.home)}/Pictures/Wallpapers`
    property var found: []
    readonly property string current: WallpaperVariants.plainOf(Config.wallpaperPath, found)
    property string applying: ""
    onCurrentChanged: { applying = ""; lister.running = true; } // Browse moves a picked file into the folder
    // Paths can differ by a symlinked folder: the file name decides
    function same(a, b) { return WallpaperVariants.fileName(a) === WallpaperVariants.fileName(b); }
    Timer { id: gaveUp; interval: 20000; onTriggered: root.applying = "" }
    Process {
        id: lister
        running: true
        command: ["find", "-L", root.folder, "-maxdepth", "2", "-type", "f",
            "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.webp", ")"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = WallpaperVariants.withoutVariants(text.split("\n").filter(l => l.length > 0).sort((a, b) => a.localeCompare(b)));
                if (list.join("\n") !== root.found.join("\n")) root.found = list;
            }
        }
    }
    Repeater {
        model: root.found
        ClippingRectangle {
            id: tile
            required property string modelData
            readonly property bool inUse: root.same(modelData, root.current)
            Layout.fillWidth: true
            implicitHeight: 112
            radius: 20
            color: Appearance.ink(0.04)
            border { width: inUse || area.containsMouse ? 2 : 1; color: inUse ? Appearance.colors.colPrimary : Appearance.ink(area.containsMouse ? 0.3 : 0.12) }
            StyledImage {
                anchors.fill: parent
                source: `file://${tile.modelData}`
                sourceSize.width: 512
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rectangle {
                visible: tile.inUse || root.applying === tile.modelData
                anchors { right: parent.right; top: parent.top; margins: 10 }
                width: 26; height: 26; radius: 13
                color: Appearance.colors.colPrimary
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.applying === tile.modelData ? "hourglass_top" : "check"
                    iconSize: 17
                    color: Appearance.colors.colOnPrimary
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (tile.inUse) return;
                    root.applying = tile.modelData;
                    gaveUp.restart();
                    Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath, "--image", tile.modelData]);
                }
            }
        }
    }
    RippleButton {
        Layout.fillWidth: true
        implicitHeight: 112
        buttonRadius: 20
        colBackground: Appearance.ink(0.035)
        colBackgroundHover: Appearance.ink(0.08)
        colRipple: Appearance.ink(0.14)
        onClicked: Quickshell.execDetached(["bash", Directories.wallpaperSwitchScriptPath])
        contentItem: Item {
            Column {
                anchors.centerIn: parent
                spacing: 4
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "add_photo_alternate"; iconSize: 26; color: Appearance.colors.colPrimary }
                StyledText { text: Translation.tr("Browse…"); color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smaller }
            }
        }
    }
}
