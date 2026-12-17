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
 * round the latest one's picture, the percentage and the count, and the latest and the rarest you have as chips (the
 * rarest lit in the second colour; each a click away in the list); All / Unlocked / Locked with their counts in a lit
 * glass capsule in its bottom-right corner, close (round) in the top one. Under it, in a well (GlassWell), the
 * achievements as glass capsules in two columns: an unlocked one's share of players in a small lit chip (under
 * 5%: Rare, in the second colour, a diamond); a locked one grey with a lock on its picture and how many have it; a
 * counted one its progress as a lit bar; a hidden one a lock and Reveal (or point at it).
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
                spacing: 3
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
                        font.variableAxes: ({}) // Not Roboto Flex's tuning
                        color: Appearance.colors.colOnArt
                    }
                    StyledText {
                        anchors.baseline: percentText.baseline
                        text: Translation.tr("%1 of %2 unlocked").arg(root.unlockedCount).arg(root.total)
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.25)
                    }
                }
                Row { // The latest and the rarest you have as chips, each a click away in the list
                    spacing: 6
                    topPadding: 4
                    visible: root.total > 0 && root.latest !== null
                    Highlight { symbol: "history"; label: Translation.tr("Latest"); achievement: root.latest; detail: root.latest ? root.shortDate(root.latest.time) : "" }
                    Highlight {
                        visible: root.rarest !== null && root.rarest.id !== root.latest?.id
                        symbol: "diamond"; lit: true
                        label: Translation.tr("Rarest"); achievement: root.rarest
                        detail: root.rarest ? `${root.percentText(root.rarest.percent)}%` : ""
                    }
                }
            }
        }
        GlassPiece { // All / Unlocked / Locked with their counts, after the trophy: one lit capsule
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
            visible: root.total > 0
            lit: true
            leadIcon: "emoji_events"
            Repeater {
                model: [
                    { key: "all", label: Translation.tr("All"), count: root.total },
                    { key: "unlocked", label: Translation.tr("Unlocked"), count: root.unlockedCount },
                    { key: "locked", label: Translation.tr("Locked"), count: root.total - root.unlockedCount }
                ]
                GlassSegment {
                    required property var modelData
                    lit: true
                    label: modelData.label
                    count: modelData.count
                    on: root.filter === modelData.key
                    onPicked: root.filter = modelData.key
                }
            }
        }
        LitButton { // A private profile: where to change it, where the filter goes
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
            visible: root.total === 0 && !root.loading && root.error === "private"
            symbol: "lock_open"
            label: Translation.tr("Steam privacy settings")
            onClicked: Qt.openUrlExternally("https://steamcommunity.com/my/edit/settings")
        }
        SheetIconButton {
            anchors { top: parent.top; topMargin: 12; right: parent.right; rightMargin: 12 }
            grouped: false
            buttonRadius: height / 2
            iconName: "close"
            tip: Translation.tr("Close")
            colBackground: root.glassOverArt
            colBackgroundHover: root.glassOverArtHover
            onClicked: root.closeRequested()
        }
    }
    GlassEdge { anchors.fill: banner; radius: banner.radius }

    // ── The achievements, in a well: two columns of rows ──
    GlassWell {
        id: well
        anchors { top: banner.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12; left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12 }
    }
    Grid { // None to show: the rows as they'll be, empty, fading out down the well
        anchors { fill: well; margins: 6 }
        visible: root.total === 0
        columns: 2
        columnSpacing: 6
        rowSpacing: 6
        Repeater {
            model: 12
            Rectangle {
                required property int index
                readonly property int line: Math.floor(index / 2)
                width: (well.width - 12 - 6) / 2
                height: 56
                radius: 22
                opacity: Math.max(0, 1 - line * 0.19)
                color: Appearance.ink(0.035)
                border { width: 1; color: Appearance.ink(0.08) }
                Rectangle { // Its picture's place
                    anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                    width: 38; height: 38
                    radius: 11
                    color: Appearance.ink(0.06)
                }
                Rectangle { // Its name's
                    x: 60; y: 17
                    width: 140 + (index * 37) % 90; height: 9; radius: 4.5
                    color: Appearance.ink(0.08)
                }
                Rectangle { // Its line's
                    x: 60; y: 32
                    width: 240 + (index * 53) % 140; height: 7; radius: 3.5
                    color: Appearance.ink(0.05)
                }
            }
        }
    }
    GridView {
        id: list
        anchors { fill: well; margins: 6 }
        visible: root.total > 0
        cellWidth: Math.floor(width / 2)
        cellHeight: 62 // 56 high, 6 apart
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
            Rectangle {
                id: row
                readonly property bool locked: !cell.modelData.unlocked
                property bool revealedByClick: false // Its Reveal chip
                // A hidden one: shown while pointed at, or once revealed
                readonly property bool hidden: locked && cell.modelData.hidden && !rowHover.hovered && !revealedByClick
                readonly property bool revealed: locked && cell.modelData.hidden && !hidden
                readonly property real percent: cell.modelData.percent ?? -1
                readonly property bool rare: percent >= 0 && percent < 5 // Under 5% of players: says so
                readonly property bool counted: locked && (cell.modelData.max ?? 0) > 0
                readonly property bool flashing: root.flashId !== "" && root.flashId === cell.modelData.id
                // 6 px between the rows and between the columns (3 off each side of the middle)
                x: cell.index % 2 === 1 ? 3 : 0
                width: cell.width - 3; height: cell.height - 6
                radius: 22
                color: flashing ? "transparent" : Appearance.ink(rowHover.hovered ? 0.07 : 0.035)
                border { width: flashing ? 0 : 1; color: Appearance.ink(0.08) }
                Behavior on color { ColorAnimation { duration: 220 } }
                HoverHandler { id: rowHover }
                LitCapsule { // Shown from the banner's Latest or Rarest: lit a moment
                    anchors.fill: parent
                    radius: parent.radius
                    visible: row.flashing
                    strength: 1.6
                }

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
                    anchors { left: icon.right; leftMargin: 12; right: side.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Row {
                        width: parent.width
                        spacing: 6
                        StyledText {
                            id: rowName
                            width: Math.min(implicitWidth, parent.width - (row.revealed ? 22 : 0))
                            text: row.hidden ? Translation.tr("Hidden achievement") : cell.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.smallie + 1
                            font.weight: Font.DemiBold
                            color: row.locked && !rowHover.hovered ? ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.3) : Appearance.colors.colOnLayer0
                            elide: Text.ElideRight
                        }
                        MaterialSymbol { // Hidden, shown while pointed at
                            anchors.verticalCenter: rowName.verticalCenter
                            visible: row.revealed
                            text: "visibility"; iconSize: 15
                            color: Appearance.colors.colPrimary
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
                Column { // When you got it and how many have it, in a chip; how far a counted one is; a locked one's share; Reveal
                    id: side
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    width: row.counted ? 110 : implicitWidth
                    spacing: 4
                    StyledText {
                        anchors.right: parent.right
                        visible: !row.locked
                        text: Qt.formatDate(new Date(cell.modelData.time * 1000), "MMM d, yyyy")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: ({})
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        anchors.right: parent.right
                        visible: row.counted
                        text: `${cell.modelData.current ?? 0} / ${cell.modelData.max ?? 0}`
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.family: Appearance.font.family.numbers
                        font.variableAxes: ({})
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }
                    Rectangle { // How far a counted one is: a lit bar
                        anchors.right: parent.right
                        visible: row.counted
                        width: 110; height: 6
                        radius: 3
                        color: Appearance.ink(0.08)
                        Rectangle {
                            width: Math.max(height, parent.width * Math.min(1, (cell.modelData.current ?? 0) / Math.max(1, cell.modelData.max ?? 1)))
                            height: parent.height
                            radius: 3
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.5) }
                                GradientStop { position: 1; color: Appearance.colors.colPrimary }
                            }
                        }
                    }
                    Item { // How many players have it: a lit chip (Rare, under 5%, in the second colour); locked, a glass one
                        id: shareChip
                        anchors.right: parent.right
                        visible: !row.counted && !row.hidden && row.percent >= 0
                        readonly property color colour: row.rare && !row.locked ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
                        width: shareRow.implicitWidth + 14
                        height: 18
                        LitCapsule {
                            visible: !row.locked
                            anchors.fill: parent
                            colour: shareChip.colour
                            strength: row.rare ? 1.6 : 0.8
                        }
                        Rectangle {
                            visible: row.locked
                            anchors.fill: parent
                            radius: height / 2
                            color: Appearance.ink(0.05)
                            border { width: 1; color: Appearance.ink(0.1) }
                        }
                        Row {
                            id: shareRow
                            anchors.centerIn: parent
                            spacing: 3
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.rare || row.locked
                                text: row.locked ? "lock" : "diamond"; iconSize: 10; fill: 1
                                color: row.locked ? Appearance.colors.colSubtext : shareChip.colour
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.locked ? Translation.tr("%1% have it").arg(root.percentText(row.percent))
                                    : row.rare ? Translation.tr("%1% · Rare").arg(root.percentText(row.percent)) : `${root.percentText(row.percent)}%`
                                font.pixelSize: 10
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: ({})
                                font.weight: Font.DemiBold
                                color: row.locked ? Appearance.colors.colOnLayer3 : ColorUtils.mix(shareChip.colour, Appearance.colors.colInk, 0.5)
                            }
                        }
                        HoverHandler { id: shareHover }
                        StyledToolTip { extraVisibleCondition: shareHover.hovered; text: Translation.tr("%1% of players have it").arg(root.percentText(row.percent)) }
                    }
                    Rectangle { // A hidden one: Reveal (or point at it), Hide once it's shown
                        anchors.right: parent.right
                        visible: row.locked && cell.modelData.hidden
                        width: revealRow.implicitWidth + 16
                        height: 22
                        radius: height / 2
                        color: Appearance.ink(revealHover.hovered ? 0.1 : 0.05)
                        border { width: 1; color: Appearance.ink(0.1) }
                        Row {
                            id: revealRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: row.revealedByClick ? "visibility_off" : "visibility"; iconSize: 12; color: Appearance.colors.colPrimary }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.revealedByClick ? Translation.tr("Hide") : Translation.tr("Reveal")
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colOnLayer3
                            }
                        }
                        HoverHandler { id: revealHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: row.revealedByClick = !row.revealedByClick }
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

    // The latest or the rarest on the art as a chip: its symbol, what it is (quiet), its name and a detail; glass, or lit
    // in the second colour (the rarest). A click shows it in the list
    component Highlight: Item {
        id: hl
        property string symbol
        property string label
        property var achievement: null
        property string detail
        property bool lit: false
        readonly property color colour: lit ? ColorUtils.mix(Appearance.colors.colTertiary, "white", Appearance.m3colors.darkmode ? 1 : 0.4) : Appearance.colors.colArtAccent
        width: hlRow.implicitWidth + 20
        height: 24
        LitCapsule {
            visible: hl.lit
            anchors.fill: parent
            colour: hl.colour
            strength: hlHover.hovered ? 1.8 : 1.3
        }
        Rectangle {
            visible: !hl.lit
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(0, 0, 0, hlHover.hovered ? 0.45 : 0.3)
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.12) }
        }
        Row {
            id: hlRow
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: hl.symbol; iconSize: 13; fill: 1; color: hl.colour }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: hl.label
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: ColorUtils.transparentize(Appearance.colors.colOnArt, 0.35)
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: hl.achievement ? `${hl.achievement.name} · ${hl.detail}` : ""
                font.pixelSize: Appearance.font.pixelSize.smallest
                font.weight: Font.DemiBold
                color: hl.lit ? ColorUtils.mix(hl.colour, "white", 0.5) : Appearance.colors.colOnArt
            }
        }
        HoverHandler { id: hlHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: if (hl.achievement) root.showAchievement(hl.achievement.id) }
    }
}
