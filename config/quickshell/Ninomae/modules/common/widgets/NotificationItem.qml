import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Quickshell.Services.Notifications

// A notification's own part of its card (Q1, see NotificationGroup). Its picture leads, with the app's icon as a badge
// on its corner; with no picture, the app's icon leads in a disc. The app's line (`line`, from the group) sits over the
// bold title and the text. A wide picture (a screenshot) is a banner across the top instead, the app's disc leading
// under it. A title that only repeats the app's name is left out: the text takes its place. In the sidebar (P1,
// sideStyle) the picture is round in a ring of the app's colour, and the title sits on the app's line (the group puts
// it there), so only the text is under it
ColumnLayout {
    id: root
    property var notificationObject
    property int bodyLines: 2
    property real litness: 1 // The group's: the newest is lit (an accent disc and ring), the others soft
    property color accent: Appearance.colors.colPrimary
    property color onAccent: Appearance.colors.colOnPrimary
    property string appIcon: ""
    property string appName: ""
    property bool urgent: false
    property bool sideStyle: false // The sidebar's look (P1): round picture, the title on the app's line
    default property alias line: lineSlot.data // The app's line, over the title
    spacing: 12

    readonly property string bodyContent: processNotificationBody(notificationObject?.body ?? "", notificationObject?.appName || notificationObject?.summary).replace(/\n/g, "<br/>")
    readonly property string summary: notificationObject?.summary ?? ""
    // The title only says which app (the launcher's "Game Launcher"): the text is the title
    readonly property bool titleIsApp: summary === "" || summary.toLowerCase() === (notificationObject?.appName || appName).toLowerCase()
    // `notify-send -i <name>` arrives as image://icon/<name>: an icon (the disc shows it), unless it's a file
    readonly property string image: notificationObject?.image ?? ""
    readonly property string givenPicture: !image.startsWith("image://icon/") ? image
        : image.substring(13).startsWith("/") ? "file://" + image.substring(13) : ""
    property string failedPicture: "" // One that won't load (a screenshot since deleted) shows nothing
    readonly property string picture: givenPicture !== failedPicture ? givenPicture : ""
    readonly property bool hasPicture: picture !== "" && probe.status === Image.Ready
    readonly property bool wide: hasPicture && probe.implicitWidth > probe.implicitHeight * 1.2
    readonly property int leadSize: wide ? 40 : sideStyle ? 46 : 60
    readonly property real leadRadius: sideStyle ? leadSize / 2 : Math.round(leadSize * 0.28)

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

    Item { // A wide picture: a banner across the top
        visible: root.wide
        Layout.fillWidth: true
        implicitHeight: Math.round(width * 9 / 16 * 0.6)
        ClippingRectangle { // Rounded without an offscreen layer per notification
            anchors.fill: parent
            radius: 14
            color: "transparent"
            Image {
                anchors.fill: parent
                source: root.wide ? root.picture : ""
                sourceSize.width: 760
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: 14
            color: "transparent"
            border { width: 1; color: ColorUtils.mix(ColorUtils.transparentize(root.accent, 0.6), Appearance.ink(0.18), root.litness) }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 14
        Item { // The lead: the picture with the app as a badge, or the app's icon in a disc
            id: lead
            Layout.alignment: Qt.AlignTop
            implicitWidth: root.leadSize
            implicitHeight: root.leadSize
            readonly property bool showPicture: root.hasPicture && !root.wide
            ClippingRectangle {
                visible: lead.showPicture
                anchors.fill: parent
                radius: root.leadRadius
                color: "transparent"
                Image { // Loaded whatever its shape: it also says whether there's a picture and whether it's wide
                    id: probe
                    anchors.fill: parent
                    source: root.picture
                    sourceSize.width: 120 // Its height follows, so its shape says wide or square
                    onStatusChanged: if (status === Image.Error) root.failedPicture = root.givenPicture
                    fillMode: Image.PreserveAspectCrop
                    verticalAlignment: Image.AlignTop // A portrait cover: its top, where the title is
                    asynchronous: true
                    cache: false
                }
            }
            Rectangle { // Its ring: the accent on the newest. The sidebar's stands off it, in the app's colour
                visible: lead.showPicture || root.sideStyle
                anchors { fill: parent; margins: root.sideStyle ? -3 : 0 }
                radius: root.sideStyle ? width / 2 : root.leadRadius
                color: "transparent"
                border {
                    width: root.sideStyle ? 1.5 : 2
                    color: root.sideStyle ? root.accent : ColorUtils.mix(ColorUtils.transparentize(root.accent, 0.45), Appearance.ink(0.18), root.litness)
                }
            }
            Rectangle { // No picture (or a banner above): the app's icon in a disc, solid accent on the newest
                visible: !lead.showPicture
                anchors.fill: parent
                radius: width / 2
                color: ColorUtils.mix(root.accent, ColorUtils.transparentize(root.accent, 0.82), root.litness)
                AppIcon {
                    anchors.centerIn: parent
                    implicitSize: Math.round(parent.width * 0.55)
                }
            }
            Rectangle { // The app's badge on the picture's corner
                visible: lead.showPicture
                anchors { right: parent.right; bottom: parent.bottom; margins: root.sideStyle ? -4 : -5 }
                width: root.sideStyle ? 20 : 26
                height: width
                radius: width / 2
                color: ColorUtils.mix(root.accent, Appearance.colors.colLayer3, root.litness)
                border { width: 2; color: ColorUtils.mix(Appearance.m3colors.m3background, root.accent, 0.75) }
                AppIcon {
                    anchors.centerIn: parent
                    implicitSize: root.sideStyle ? 12 : 15
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2
            Item { // The app's line
                id: lineSlot
                Layout.fillWidth: true
                implicitHeight: childrenRect.height
            }
            StyledText { // The title, or the text when the title only names the app (the sidebar's title is on the line)
                Layout.fillWidth: true
                visible: text !== "" && !(root.sideStyle && !root.titleIsApp)
                text: root.titleIsApp ? root.bodyContent : root.summary
                textFormat: root.titleIsApp ? Text.StyledText : Text.PlainText // A title is plain text by spec; markup would load <img>
                wrapMode: Text.Wrap
                maximumLineCount: root.titleIsApp ? root.bodyLines : 2
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Bold
                color: Appearance.colors.colOnSurface
            }
            StyledText {
                Layout.fillWidth: true
                visible: !root.titleIsApp && root.bodyContent !== ""
                text: root.bodyContent
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.bodyLines
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.sideStyle ? ColorUtils.mix(Appearance.colors.colOnSurfaceVariant, Appearance.colors.colOnSurface, 0.5)
                    : Appearance.colors.colOnSurfaceVariant
                onLinkActivated: (link) => {
                    StringUtils.openWebLink(link) // Any app's text: only web and email links
                    GlobalStates.sidebarRightOpen = false
                }
                PointingHandLinkHover {}
            }
        }
    }

    // The app's icon (or its symbol), on the accent on the newest
    component AppIcon: NotificationAppIcon {
        image: root.image.startsWith("image://icon/") ? root.image : ""
        appIcon: root.appIcon
        appName: root.appName
        summary: root.summary
        body: root.notificationObject?.body ?? ""
        urgency: root.urgent ? NotificationUrgency.Critical : NotificationUrgency.Normal
        materialIconScale: 0.85
        appIconScale: 0.9
        symbolColour: ColorUtils.mix(root.onAccent, root.accent, root.litness)
        color: "transparent"
    }
}
