import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets

/**
 * A Steam game's achievements in a panel growing up out of the launcher (LauncherTopPanel). Read from the Steam
 * client's own files, or for games it hasn't loaded on this PC from your Steam profile, with each one's share of
 * players and, for ones a game counts up, how far you are (scripts/game-launcher/steam_achievements.py, which also
 * orders them: unlocked newest first, then locked ones you're halfway through, then the rest most common first).
 *
 * On top, the game's art on a smooth edge (GlassEdge, as Captures' and News'): on its left how far you are, a ring
 * round the latest one's picture, the percentage and the count, and the latest and the rarest you have as two joined
 * pieces of light glass with their pictures (the rarest tinted in the second colour; each a click away in the list);
 * All / Unlocked / Locked as joined pieces in its bottom-right corner, each count in a disc (solid and glowing on the
 * one chosen), close (round) in the top one. Under it, in a well (GlassWell), the achievements in two columns, each
 * one stack of rows 2 px apart, round only at its top and foot. A row is two pieces: its picture, name (with when you
 * got it beside it) and line, then a full-height piece with how many players have it, big over its word (under 5%:
 * Rare, tinted in the second colour, a diamond). A locked one is grey with a lock on its picture; a counted one shows
 * how far beside its name (in the accent) and its end fills from the foot; a hidden one shows a lock, and its end is
 * Reveal / Hide (or point at it).
 *
 * With none to show (loading, a game without any, a private profile, Steam out of reach) the page keeps its shape, as
 * Captures' does: the banner with an empty ring and what's wrong where the percentage goes, the well's rows empty and
 * fading out. A private profile gets Steam's privacy settings where the filter goes.
 */
LauncherTopPanel {
    id: root
    required property var game
    panelWidth: 1240
    panelHeight: 640
    clipContent: true

    readonly property var achievementData: GameLauncherService.achievementsFor === (game?.id ?? "") ? GameLauncherService.achievements : null
    readonly property var all: achievementData?.achievements ?? []
    readonly property int total: achievementData?.total ?? 0
    readonly property int unlockedCount: achievementData?.unlocked ?? 0
    property string filter: "all" // all | unlocked | locked
    readonly property var visibleAchievements: all.filter(a => filter === "all" || (filter === "unlocked") === a.unlocked)
    readonly property real fraction: total > 0 ? unlockedCount / total : 0
    // None to show: why. Games that aren't on this PC come from the Steam profile (scripts/game-launcher/steam_achievements.py)
    readonly property bool loading: GameLauncherService.achievementsLoading
    readonly property string error: achievementData?.error ?? ""
    readonly property string emptyTitle: loading ? Translation.tr("Loading achievements…")
        : error === "private" ? Translation.tr("Achievements are hidden")
        : error === "offline" ? Translation.tr("Couldn't reach Steam")
        : Translation.tr("No achievements")
    readonly property string emptyHint: loading ? ""
        : error === "private" ? Translation.tr("Your Steam profile's game details are private, and this game isn't on this PC")
        : error === "offline" ? Translation.tr("This game isn't on this PC, so they come from your Steam profile")
        : Translation.tr("Steam lists none for %1").arg(game?.name ?? Translation.tr("this game"))
    function percentText(p) { return p < 1 ? p.toFixed(1) : String(Math.round(p)); }
    // The latest one unlocked (the ring's picture) and the rarest you have
    readonly property var latest: all.filter(a => a.unlocked).reduce((best, a) => !best || a.time > best.time ? a : best, null)
    readonly property var rarest: all.filter(a => a.unlocked && a.percent >= 0).reduce((best, a) => !best || a.percent < best.percent ? a : best, null)
    // "Jul 24", with the year only when it isn't this year's
    function shortDate(seconds) {
        const d = new Date(seconds * 1000);
        return Qt.formatDate(d, d.getFullYear() === new Date().getFullYear() ? "MMM d" : "MMM d, yyyy");
    }
    // An achievement (the latest or the rarest, clicked), in the list: every one shown, scrolled to it, lit a moment
    property string flashId: ""
    Timer { id: flashTimer; interval: 1600; onTriggered: root.flashId = "" }
    function showAchievement(id) {
        filter = "all";
        Qt.callLater(() => {
            const i = visibleAchievements.findIndex(a => a.id === id);
            if (i < 0) return;
            list.positionViewAtIndex(i, GridView.Contain);
            flashId = id;
            flashTimer.restart();
        });
    }

    onShownChanged: {
        if (!shown) return;
        filter = "all";
        GameLauncherService.loadAchievements(game);
    }
    function handleKey(key) {
        if (key === Qt.Key_Escape) { closeRequested(); return true; }
        if (key === Qt.Key_Up || key === Qt.Key_Down) { // A row at a time
            const maxY = list.originY + Math.max(0, list.contentHeight - list.height);
            list.contentY = Math.max(list.originY, Math.min(list.contentY + (key === Qt.Key_Up ? -1 : 1) * list.cellHeight, maxY));
            return true;
        }
        return key === Qt.Key_Left || key === Qt.Key_Right; // Don't leave the page from under the panel
    }

    // Pieces on the art: a light glass, so they show on its dark shade
    readonly property color artPiece: Qt.rgba(1, 1, 1, 0.09)
    readonly property color artPieceHover: Qt.rgba(1, 1, 1, 0.15)

    // ── The art across the top: how far you are on its left, the filter and close in its corners ──
    ArtBanner {
        id: banner
        anchors { top: parent.top; topMargin: 12; left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12 }
        height: 120
        game: root.game
        showCover: false // The ring is there instead
        shadeMid: 0.62; shadeEnd: 0.6

        Row {
            anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 16
            Item { // How far, as a ring round the latest one (a click shows it in the list)
                id: ring
                readonly property real size: 68
                readonly property real stroke: 4
                anchors.verticalCenter: parent.verticalCenter
                width: size; height: size
                property real shownFraction: root.fraction
                Behavior on shownFraction { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { // The track
                        strokeColor: ColorUtils.transparentize("white", 0.82); strokeWidth: ring.stroke; fillColor: "transparent"
                        PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath { // How far, from the top, clockwise
                        strokeColor: Appearance.colors.colArtAccent; strokeWidth: ring.stroke; fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * ring.shownFraction }
                    }
                }
                ClippingRectangle { // Round, as the ring: 3 px of air inside its stroke all the way round
                    anchors.centerIn: parent
                    width: 54; height: 54
                    radius: width / 2
                    color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.4)
                    Image {
                        anchors.fill: parent
                        source: root.latest?.icon ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize: Qt.size(64, 64)
                    }
                    MaterialSymbol { // None unlocked yet
                        anchors.centerIn: parent
                        visible: root.latest === null
                        text: "emoji_events"; iconSize: 24
                        color: Appearance.colors.colPrimary
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.latest !== null
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.showAchievement(root.latest.id)
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                StyledText { // None to show: what's wrong where the percentage goes
                    visible: root.total === 0
                    text: root.emptyTitle
                    font.pixelSize: 28
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnArt
                }
                StyledText {
                    visible: root.total === 0 && text !== ""
                    text: root.emptyHint
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
                }
                Row {
                    visible: root.total > 0
                    spacing: 10
                    StyledText {
                        id: percentText
                        text: root.unlockedCount === root.total ? Translation.tr("All") : `${Math.floor(root.fraction * 100)}%`
                        font.pixelSize: 32
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: Appearance.font.variableAxes.numbersRegular
                        color: Appearance.colors.colOnArt
                    }
                    StyledText {
                        anchors.baseline: percentText.baseline
                        text: Translation.tr("%1 of %2 unlocked").arg(root.unlockedCount).arg(root.total)
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
                    }
                }
                Row { // The latest and the rarest you have, joined, each a click away in the list
                    spacing: 2
                    visible: root.total > 0 && root.latest !== null
                    Highlight {
                        label: Translation.tr("Latest"); achievement: root.latest
                        detail: root.latest ? root.shortDate(root.latest.time) : ""
                        last: !rarestPiece.visible
                    }
                    Highlight {
                        id: rarestPiece
                        visible: root.rarest !== null && root.rarest.id !== root.latest?.id
                        first: false; rare: true
                        label: Translation.tr("Rarest"); achievement: root.rarest
                        detail: root.rarest ? `${root.percentText(root.rarest.percent)}%` : ""
                    }
                }
            }
        }
        Row { // All / Unlocked / Locked, joined, the count in a disc (solid and glowing on the one chosen)
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
            visible: root.total > 0
            spacing: 2
            Repeater {
                model: [
                    { key: "all", label: Translation.tr("All"), count: root.total },
                    { key: "unlocked", label: Translation.tr("Unlocked"), count: root.unlockedCount },
                    { key: "locked", label: Translation.tr("Locked"), count: root.total - root.unlockedCount }
                ]
                FilterTab {
                    required property var modelData
                    required property int index
                    first: index === 0; last: index === 2
                    label: modelData.label
                    count: modelData.count
                    on: root.filter === modelData.key
                    onClicked: root.filter = modelData.key
                }
            }
        }
        RippleButton { // A private profile: where to change it, where the filter goes
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
            visible: root.total === 0 && !root.loading && root.error === "private"
            focusPolicy: Qt.NoFocus
            implicitWidth: privacyRow.implicitWidth + 30
            implicitHeight: 36
            padding: 0; horizontalPadding: 0
            buttonRadius: height / 2
            colBackground: ColorUtils.mix(Appearance.colors.colPrimary, root.artPiece, 0.3)
            colBackgroundHover: ColorUtils.mix(Appearance.colors.colPrimary, root.artPiece, 0.4)
            colRipple: Qt.rgba(1, 1, 1, 0.2)
            onClicked: Qt.openUrlExternally("https://steamcommunity.com/my/edit/settings")
            contentItem: Item {
                Row {
                    id: privacyRow
                    anchors.centerIn: parent
                    spacing: 8
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "lock_open"; iconSize: 17; fill: 1; color: Appearance.colors.colArtAccent }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Steam privacy settings")
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnArt
                    }
                }
            }
        }
        SheetIconButton {
            anchors { top: parent.top; topMargin: 12; right: parent.right; rightMargin: 12 }
            grouped: false
            buttonRadius: height / 2
            iconName: "close"
            tip: Translation.tr("Close")
            colBackground: root.artPiece
            colBackgroundHover: root.artPieceHover
            onClicked: root.closeRequested()
        }
    }
    GlassEdge { anchors.fill: banner; radius: banner.radius }

    // ── The achievements, in a well: two columns, each one stack of rows 2 px apart ──
    GlassWell {
        id: well
        anchors { top: banner.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12; left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12 }
    }
    Grid { // None to show: the rows as they'll be, empty, fading out down the well
        anchors { fill: well; margins: 6 }
        visible: root.total === 0
        columns: 2
        columnSpacing: 6
        rowSpacing: 2
        Repeater {
            model: 12
            Item {
                id: ghost
                required property int index
                readonly property int line: Math.floor(index / 2)
                readonly property real topRadius: line === 0 ? 18 : 5
                width: (well.width - 12 - 6) / 2
                height: 56
                opacity: Math.max(0, 1 - line * 0.19)
                Rectangle { // Its main piece
                    id: ghostMain
                    width: parent.width - 80; height: parent.height
                    topLeftRadius: ghost.topRadius; bottomLeftRadius: 5; topRightRadius: 5; bottomRightRadius: 5
                    color: Appearance.ink(0.035)
                    Rectangle { // Its picture's place
                        anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                        width: 38; height: 38
                        radius: 11
                        color: Appearance.ink(0.06)
                    }
                    Rectangle { // Its name's
                        x: 59; y: 17
                        width: 140 + (ghost.index * 37) % 90; height: 9; radius: 4.5
                        color: Appearance.ink(0.08)
                    }
                    Rectangle { // Its line's
                        x: 59; y: 32
                        width: 220 + (ghost.index * 53) % 120; height: 7; radius: 3.5
                        color: Appearance.ink(0.05)
                    }
                }
                Rectangle { // Its share's
                    x: ghostMain.width + 2
                    width: 78; height: parent.height
                    topLeftRadius: 5; bottomLeftRadius: 5; topRightRadius: ghost.topRadius; bottomRightRadius: 5
                    color: Appearance.ink(0.035)
                    Rectangle { anchors.centerIn: parent; width: 30; height: 11; radius: 5.5; color: Appearance.ink(0.08) }
                }
            }
        }
    }
    GridView {
        id: list
        anchors { fill: well; margins: 6 }
        visible: root.total > 0
        cellWidth: Math.floor(width / 2)
        cellHeight: 58 // 56 high, 2 apart: one stack
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Its edges fade into the well while there's more to scroll to (only then: no layer otherwise)
        layer.enabled: !(atYBeginning && atYEnd)
        layer.effect: ScrollFadeMask { topActive: !list.atYBeginning; bottomActive: !list.atYEnd }
        model: root.visibleAchievements
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: list.cellWidth; height: list.cellHeight
            Item {
                id: row
                readonly property bool locked: !cell.modelData.unlocked
                property bool revealedByClick: false // Its Reveal piece
                // A hidden one: shown while pointed at, or once revealed
                readonly property bool secret: locked && cell.modelData.hidden
                readonly property bool hidden: secret && !rowHover.hovered && !revealedByClick
                readonly property bool revealed: secret && !hidden
                readonly property real percent: cell.modelData.percent ?? -1
                readonly property bool rare: !locked && percent >= 0 && percent < 5 // Under 5% of players: says so
                readonly property bool counted: locked && (cell.modelData.max ?? 0) > 0
                readonly property real progress: counted ? Math.min(1, (cell.modelData.current ?? 0) / Math.max(1, cell.modelData.max)) : 0
                readonly property bool flashing: root.flashId !== "" && root.flashId === cell.modelData.id
                // The stack's ends: round at the top of the first line and the foot of the last one in each column
                readonly property real topRadius: cell.index < 2 ? 18 : 5
                readonly property real footRadius: cell.index + 2 >= list.count ? 18 : 5
                // 6 px between the columns (3 off each side of the middle)
                x: cell.index % 2 === 1 ? 3 : 0
                width: cell.width - 3; height: cell.height - 2
                HoverHandler { id: rowHover }

                Rectangle { // What it is: its picture, name and line
                    id: main
                    width: parent.width - share.width - 2; height: parent.height
                    topLeftRadius: row.topRadius; bottomLeftRadius: row.footRadius; topRightRadius: 5; bottomRightRadius: 5
                    color: row.flashing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75) : Appearance.ink(rowHover.hovered ? 0.08 : 0.045)
                    Behavior on color { ColorAnimation { duration: 220 } }

                    ClippingRectangle { // Its picture (grey with a lock while locked, only a lock while hidden)
                        id: icon
                        anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                        width: 38; height: 38
                        radius: 11
                        color: ColorUtils.transparentize(Appearance.colors.colInk, 0.94)
                        Image {
                            anchors.fill: parent
                            visible: !row.hidden
                            source: row.hidden ? "" : row.locked ? cell.modelData.iconGray : cell.modelData.icon
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 80
                            opacity: row.locked ? 0.55 : 1
                        }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: row.locked && !row.revealed
                            text: "lock"
                            iconSize: row.hidden ? 18 : 16
                            fill: 1
                            color: row.hidden ? Appearance.colors.colSubtext : Appearance.colors.colInk
                        }
                    }
                    Column {
                        anchors { left: icon.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Row { // Its name, then when you got it (quiet) or how far a counted one is (in the accent)
                            width: parent.width
                            spacing: 6
                            StyledText {
                                id: rowName
                                width: Math.min(implicitWidth, parent.width - (aside.visible ? aside.implicitWidth + 6 : 0) - (seen.visible ? 21 : 0))
                                text: row.hidden ? Translation.tr("Hidden achievement") : cell.modelData.name
                                font.pixelSize: Appearance.font.pixelSize.smallie + 1
                                font.weight: Font.DemiBold
                                color: row.locked && !rowHover.hovered ? ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.3) : Appearance.colors.colOnLayer0
                                elide: Text.ElideRight
                            }
                            MaterialSymbol { // Hidden, shown while pointed at
                                id: seen
                                anchors.verticalCenter: rowName.verticalCenter
                                visible: row.revealed
                                text: "visibility"; iconSize: 15
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                id: aside
                                anchors.baseline: rowName.baseline
                                visible: !row.locked || row.counted
                                text: row.counted ? `${cell.modelData.current ?? 0} / ${cell.modelData.max}`
                                    : Qt.formatDate(new Date(cell.modelData.time * 1000), "MMM d, yyyy")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: row.counted ? Appearance.font.variableAxes.numbersMedium : Appearance.font.variableAxes.numbersRegular
                                color: row.counted ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                        }
                        StyledText {
                            width: parent.width
                            text: row.hidden ? Translation.tr("Unlock it to see what it is, or reveal it") : cell.modelData.description
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                }

                // Its end, a full-height piece: how many players have it, big over its word (Rare in the second
                // colour); a counted one how far, filled from the foot; a hidden one Reveal / Hide
                Rectangle {
                    id: share
                    anchors.right: parent.right
                    width: 78; height: parent.height
                    topLeftRadius: 5; bottomLeftRadius: 5; topRightRadius: row.topRadius; bottomRightRadius: row.footRadius
                    readonly property bool button: row.secret
                    color: row.flashing ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.75)
                        : button ? ColorUtils.transparentize(Appearance.colors.colPrimary, shareHover.hovered ? 0.72 : 0.8)
                        : row.rare ? ColorUtils.transparentize(Appearance.colors.colTertiary, 0.78)
                        : Appearance.ink(rowHover.hovered ? 0.08 : 0.045)
                    Behavior on color { ColorAnimation { duration: 220 } }
                    Rectangle { // How far a counted one is, from the foot
                        visible: row.counted
                        anchors.bottom: parent.bottom
                        width: parent.width; height: parent.height * row.progress
                        bottomRightRadius: row.footRadius; bottomLeftRadius: 5
                        topLeftRadius: row.progress > 0.95 ? 5 : 0; topRightRadius: row.progress > 0.95 ? row.topRadius : 0
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.62)
                    }
                    Column {
                        anchors.centerIn: parent
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !share.button
                            text: row.counted ? `${Math.floor(row.progress * 100)}%` : row.percent >= 0 ? `${root.percentText(row.percent)}%` : "–"
                            font.pixelSize: 17
                            font.family: Appearance.font.family.numbers
                            font.variableAxes: Appearance.font.variableAxes.numbersBold
                            color: row.counted ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.3)
                                : row.rare ? ColorUtils.mix(Appearance.colors.colTertiary, Appearance.colors.colInk, 0.35)
                                : row.locked ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer0
                        }
                        MaterialSymbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: share.button
                            text: row.revealedByClick ? "visibility_off" : "visibility"; iconSize: 18
                            color: Appearance.colors.colPrimary
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.rare && !share.button
                                text: "diamond"; iconSize: 11; fill: 1
                                color: Appearance.colors.colTertiary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: share.button ? (row.revealedByClick ? Translation.tr("Hide") : Translation.tr("Reveal"))
                                    : row.counted ? Translation.tr("there")
                                    : row.rare ? Translation.tr("Rare")
                                    : row.locked ? Translation.tr("have it") : Translation.tr("of players")
                                font.pixelSize: 10
                                font.weight: row.rare || share.button ? Font.DemiBold : Font.Normal
                                color: share.button ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.45)
                                    : row.rare ? Appearance.colors.colTertiary : Appearance.colors.colSubtext
                            }
                        }
                    }
                    HoverHandler { id: shareHover; cursorShape: share.button ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler { enabled: share.button; onTapped: row.revealedByClick = !row.revealedByClick }
                    StyledToolTip {
                        extraVisibleCondition: shareHover.hovered && !share.button && row.percent >= 0
                        text: row.counted ? Translation.tr("%1 of %2, and %3% of players have it").arg(cell.modelData.current ?? 0).arg(cell.modelData.max).arg(root.percentText(row.percent))
                            : Translation.tr("%1% of players have it").arg(root.percentText(row.percent))
                    }
                }
            }
        }
    }

    StyledText { // A filter with none under it (a game you have them all of, or none yet)
        anchors.centerIn: well
        visible: root.total > 0 && root.visibleAchievements.length === 0
        text: root.filter === "locked" ? Translation.tr("You have every one") : Translation.tr("None unlocked yet")
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }

    // The latest or the rarest on the art: a light glass piece, the two joined, with its picture, what it is (quiet),
    // its name and a detail; the rarest tinted in the second colour. A click shows it in the list
    component Highlight: Rectangle {
        id: hl
        property string label
        property var achievement: null
        property string detail
        property bool rare: false
        property bool first: true
        property bool last: true
        readonly property real _left: first ? height / 2 : 5
        readonly property real _right: last ? height / 2 : 5
        width: hlRow.implicitWidth + 22
        height: 28
        topLeftRadius: _left; bottomLeftRadius: _left
        topRightRadius: _right; bottomRightRadius: _right
        color: rare ? ColorUtils.mix(Appearance.colors.colTertiary, hlHover.hovered ? root.artPieceHover : root.artPiece, 0.3)
            : hlHover.hovered ? root.artPieceHover : root.artPiece
        Behavior on color { ColorAnimation { duration: 120 } }
        Row {
            id: hlRow
            anchors.centerIn: parent
            spacing: 6
            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20; radius: 10
                color: Qt.rgba(1, 1, 1, 0.1)
                Image {
                    anchors.fill: parent
                    source: hl.achievement?.icon ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(40, 40)
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: hl.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.35)
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: hl.achievement ? `${hl.achievement.name} · ${hl.detail}` : ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnArt
            }
        }
        HoverHandler { id: hlHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: if (hl.achievement) root.showAchievement(hl.achievement.id) }
    }

    // A filter choice on the art, the three joined: its words and its count in a disc; the one chosen tinted, its
    // disc solid in the accent with a soft ring
    component FilterTab: RippleButton {
        id: tab
        property bool first: false
        property bool last: false
        property string label
        property int count: 0
        property bool on: false
        focusPolicy: Qt.NoFocus // The details page keeps the keys
        implicitWidth: tabRow.implicitWidth + 28
        implicitHeight: 36
        padding: 0; horizontalPadding: 0
        buttonRadius: 5
        buttonRadiusLeft: first ? height / 2 : 5
        buttonRadiusRight: last ? height / 2 : 5
        colBackground: on ? ColorUtils.mix(Appearance.colors.colPrimary, root.artPiece, 0.3) : root.artPiece
        colBackgroundHover: on ? ColorUtils.mix(Appearance.colors.colPrimary, root.artPiece, 0.38) : root.artPieceHover
        colRipple: Qt.rgba(1, 1, 1, 0.2)
        contentItem: Item {
            Row {
                id: tabRow
                anchors.centerIn: parent
                spacing: 8
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: tab.label
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: tab.on ? Font.DemiBold : Font.Medium
                    color: tab.on ? ColorUtils.mix(Appearance.colors.colArtAccent, "white", 0.5) : Appearance.colors.colOnArt
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(20, countText.implicitWidth + 10); height: 20
                    radius: height / 2
                    color: tab.on ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, 0.12)
                    Rectangle { // A soft ring of the accent round it
                        visible: tab.on
                        anchors.centerIn: parent
                        width: parent.width + 6; height: parent.height + 6; radius: height / 2
                        z: -1
                        color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.8)
                    }
                    StyledText {
                        id: countText
                        anchors.centerIn: parent
                        text: tab.count
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: Appearance.font.variableAxes.numbersSemiBold
                        color: tab.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnArt
                    }
                }
            }
        }
    }
}
