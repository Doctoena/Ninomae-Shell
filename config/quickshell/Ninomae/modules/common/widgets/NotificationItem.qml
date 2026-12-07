import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// A notification's own part of its card (P4, see NotificationGroup): its bold title and text, its picture beside them.
// A wide picture (a screenshot) shows as a small 16:9 frame, a square one (an avatar, a game's icon) as a squircle
RowLayout {
    id: root
    property var notificationObject
    property int bodyLines: 2
    spacing: 12
    readonly property string bodyContent: processNotificationBody(notificationObject?.body ?? "", notificationObject?.appName || notificationObject?.summary).replace(/\n/g, "<br/>")
    // `notify-send -i <name>` arrives as image://icon/<name>: an icon (the app line shows it), unless it's a file
    readonly property string image: notificationObject?.image ?? ""
    readonly property string givenPicture: !image.startsWith("image://icon/") ? image
        : image.substring(13).startsWith("/") ? "file://" + image.substring(13) : ""
    property string failedPicture: "" // One that won't load (a screenshot since deleted) shows nothing

    function processNotificationBody(body, appName) {
        // No <img> tags: Qt would load them, and a remote one tells its server you're looking (tracking
        // pixel). App icons and image previews come from their own fields, not the body
        let processedBody = (body ?? "").replace(/<\s*img\b[^>]*>/gi, "");
        const lowerApp = (appName ?? "").toLowerCase();
        if (["brave", "chrome", "chromium", "vivaldi", "opera", "microsoft edge"].some(name => lowerApp.includes(name))) {
            const lines = processedBody.split('\n\n');
            if (lines.length > 1 && lines[0].startsWith('<a'))
                processedBody = lines.slice(1).join('\n\n');
        }
        return processedBody;
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: 2
        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.notificationObject?.summary || ""
            textFormat: Text.PlainText // Plain text by spec; markup here would also load <img>
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Bold
            color: Appearance.colors.colOnSurface
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.bodyContent !== ""
            text: root.bodyContent
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: root.bodyLines
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnSurfaceVariant
            onLinkActivated: (link) => {
                StringUtils.openWebLink(link) // Any app's text: only web and email links
                GlobalStates.sidebarRightOpen = false
            }
            PointingHandLinkHover {}
        }
    }
    Item { // The picture, framed
        id: frame
        readonly property bool wide: picture.implicitWidth > picture.implicitHeight * 1.2
        readonly property real radius: wide ? 8 : 12
        visible: root.givenPicture !== "" && root.givenPicture !== root.failedPicture && picture.status === Image.Ready
        Layout.alignment: Qt.AlignTop
        implicitWidth: wide ? 112 : 44
        implicitHeight: wide ? 63 : 44
        ClippingRectangle { // Rounded without an offscreen layer per notification
            anchors.fill: parent
            radius: frame.radius
            color: "transparent"
            Image {
                id: picture
                anchors.fill: parent
                source: root.givenPicture !== root.failedPicture ? root.givenPicture : ""
                sourceSize.width: 224 // Its height follows, so its shape says wide or square
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                onStatusChanged: if (status === Image.Error) root.failedPicture = root.givenPicture
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: frame.radius
            color: "transparent"
            border { width: 1; color: Appearance.ink(0.18) }
        }
    }
}
