pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

/**
 * The recorder window's right side: the newest recording big, its name and buttons on the piece under it, the rest as
 * joined rows. A row shows Play and ⋯, with Edit and Copy too when pointed at; ⋯ opens the rest (Rename, Show in
 * folder, Trash) beside them, Play staying where it was.
 */
ColumnLayout {
    id: root
    required property RecorderService recorder
    readonly property var recordings: recorder.recordings
    // By file, not by row: the rows are made anew whenever the list is read
    property string opened: "" // The row with all its buttons out
    property string renaming: ""
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: [Translation.tr("Recordings"), ...(root.recordings.length > 0 ? [root.recordings.length, root.recorder.size(root.recorder.recordingsBytes)] : []),
                ...(root.recorder.saveProgress >= 0 ? [Translation.tr("Saving %1 %").arg(Math.round(root.recorder.saveProgress * 100))] : [])].join(" · ")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtextGlass
        }
        StyledText {
            text: Translation.tr("Open folder")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: folderLink.containsMouse ? Appearance.colors.colOnLayer0 : Appearance.colors.colPrimary
            MouseArea {
                id: folderLink
                anchors { fill: parent; margins: -4 }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.recorder.openFolder()
            }
        }
    }

    FlatPiece { // None yet
        visible: root.recordings.length === 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 18
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 60
            spacing: 6
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "videocam"
                iconSize: 36
                color: Appearance.colors.colSubtextGlass
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Translation.tr("No recordings yet")
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: Translation.tr("They show here once you've made one, and in %1").arg(root.recorder.options.folder.replace(/\//g, "/\u2060"))
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtextGlass
            }
        }
    }

    ColumnLayout {
        id: list
        visible: root.recordings.length > 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 2
        readonly property var newest: root.recordings[0] ?? null

        ClippingRectangle { // The newest
            id: picture
            Layout.fillWidth: true
            implicitHeight: width * 9 / 16
            Layout.maximumHeight: Math.max(120, list.height - 160) // In a wide, short window the rows keep some room
            radius: 5
            topLeftRadius: 18
            topRightRadius: 18
            color: Appearance.recess(0.3)
            Image {
                anchors.fill: parent
                source: list.newest?.thumb ? `file://${list.newest.thumb}` : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 512
                asynchronous: true
            }
            RippleButton {
                anchors.centerIn: parent
                implicitWidth: 48
                implicitHeight: 48
                buttonRadius: 24
                padding: 0
                horizontalPadding: 0
                colBackground: Qt.rgba(0, 0, 0, 0.5)
                colBackgroundHover: Qt.rgba(0, 0, 0, 0.65)
                onClicked: root.recorder.play(list.newest.file)
                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "play_arrow"; iconSize: 28; fill: 1; color: "white" }
            }
            Rectangle { // How long
                anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                width: length.implicitWidth + 16
                height: 22
                radius: 11
                color: Qt.rgba(0, 0, 0, 0.55)
                StyledText {
                    id: length
                    anchors.centerIn: parent
                    text: list.newest ? root.recorder.clock(list.newest.seconds) : ""
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: "white"
                }
            }
        }
        FlatPiece {
            Layout.fillWidth: true
            implicitHeight: 46
            bottomLeftRadius: root.recordings.length === 1 ? 18 : 5
            bottomRightRadius: bottomLeftRadius
            Words {
                anchors { left: parent.left; leftMargin: 14; right: newestActions.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                recording: list.newest
                line: list.newest ? [root.recorder.when(list.newest.modified), root.recorder.size(list.newest.bytes)].join(" · ") : ""
            }
            Actions {
                id: newestActions
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                recording: list.newest
                all: true
            }
        }
        ListView { // The rest
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: root.recordings.slice(1)
            delegate: FlatPiece {
                id: row
                required property var modelData
                required property int index
                readonly property bool isOpen: root.opened === modelData.file
                width: ListView.view.width
                height: 54
                hovered: pointer.hovered
                bottomLeftRadius: index === ListView.view.count - 1 ? 18 : 5
                bottomRightRadius: bottomLeftRadius
                HoverHandler { id: pointer }
                ClippingRectangle {
                    id: frame
                    anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
                    width: 71
                    height: 40
                    radius: 7
                    bottomLeftRadius: row.bottomLeftRadius > 5 ? 11 : 7 // Round with the row's own corner
                    color: Appearance.recess(0.3)
                    Image {
                        anchors.fill: parent
                        source: row.modelData.thumb ? `file://${row.modelData.thumb}` : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 142
                        asynchronous: true
                    }
                }
                Words {
                    anchors { left: frame.right; leftMargin: 12; right: actions.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    recording: row.modelData
                    line: [root.recorder.when(row.modelData.modified), root.recorder.clock(row.modelData.seconds), root.recorder.size(row.modelData.bytes)].join(" · ")
                }
                Actions {
                    id: actions
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    recording: row.modelData
                    all: row.isOpen
                    some: pointer.hovered
                    inRow: true
                }
            }
        }
    }

    // A recording's name over its details; renaming, the name's a text box (Enter or a click elsewhere keeps it, Esc doesn't)
    component Words: Column {
        id: words
        property var recording
        property string line
        readonly property bool renaming: !!recording && root.renaming === recording.file
        readonly property string name: recording ? root.recorder.shownName(recording.name) : ""
        spacing: 1
        StyledText {
            visible: !words.renaming
            width: parent.width
            elide: Text.ElideRight
            text: words.name
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer0
        }
        Loader {
            active: words.renaming
            visible: active
            width: parent.width
            sourceComponent: StyledTextInput {
                id: input
                property bool done: false
                function finish(keep) {
                    if (done) return; // Losing the keys as it closes comes back here
                    done = true;
                    if (keep && text.trim() !== words.name) root.recorder.rename(words.recording.file, text);
                    root.renaming = "";
                }
                text: words.name
                clip: true
                maximumLength: 100
                selectByMouse: true
                color: Appearance.colors.colPrimary
                Component.onCompleted: { forceActiveFocus(); selectAll(); }
                onActiveFocusChanged: if (!activeFocus) finish(true)
                Keys.onPressed: event => { // The rest of the keys stay here too: the window's Enter starts a recording
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) finish(true);
                    else if (event.key === Qt.Key_Escape) finish(false);
                    else if (event.key !== Qt.Key_Up && event.key !== Qt.Key_Down
                        && !(event.key === Qt.Key_Left && cursorPosition === 0) && !(event.key === Qt.Key_Right && cursorPosition === length)) return;
                    event.accepted = true;
                }
            }
        }
        StyledText {
            width: parent.width
            elide: Text.ElideRight
            text: words.renaming ? Translation.tr("Enter keeps the name") : words.line
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtextGlass
        }
    }
    component Actions: Row {
        id: acts
        property var recording
        property bool all: false
        property bool some: false // Edit and Copy (pointed at)
        property bool inRow: false // With Play and ⋯: the newest has its Play on the picture
        property bool copied: false
        Timer { id: copiedTimer; interval: 1500; onTriggered: acts.copied = false }
        IconDisc {
            visible: acts.all
            symbol: "delete"
            tip: Translation.tr("Move to the Trash")
            onClicked: root.recorder.trash(acts.recording.file)
        }
        IconDisc {
            visible: acts.all
            symbol: "folder_open"
            tip: Translation.tr("Show in folder")
            onClicked: root.recorder.show(acts.recording.file)
        }
        IconDisc {
            visible: acts.all
            symbol: "edit"
            tip: Translation.tr("Rename")
            onClicked: root.renaming = acts.recording.file
        }
        IconDisc {
            visible: acts.all || acts.some
            symbol: "movie_edit"
            tip: Translation.tr("Cut, crop and more")
            enabled: root.recorder.saveProgress < 0 && (acts.recording?.seconds ?? 0) >= 2
            onClicked: root.recorder.editFile = acts.recording.file
        }
        IconDisc {
            visible: acts.all || acts.some
            symbol: acts.copied ? "check" : "content_copy"
            tip: Translation.tr("Copy, to paste in a chat")
            onClicked: { root.recorder.copy(acts.recording.file); acts.copied = true; copiedTimer.restart(); }
        }
        IconDisc {
            visible: acts.inRow
            symbol: "play_arrow"
            tip: Translation.tr("Play")
            onClicked: root.recorder.play(acts.recording.file)
        }
        IconDisc {
            visible: acts.inRow
            symbol: "more_horiz"
            tip: acts.all ? Translation.tr("Less") : Translation.tr("More")
            on: acts.all
            onClicked: root.opened = acts.all ? "" : acts.recording.file
        }
    }
}
