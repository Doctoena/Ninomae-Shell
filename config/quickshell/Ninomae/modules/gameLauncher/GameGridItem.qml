import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell.Widgets
Item {
    id: root
    required property var game
    signal gameLaunched(var game)
    signal gamePressed(var game) // Mouse down: its page can start being made before the click lands
    property bool hovered: mouseArea.containsMouse || favMouseArea.containsMouse || stateHoverHandler.hovered || hoverInfoBar.buttonHovered
    property bool _debouncedHover: false
    property bool showHoverEffect: _debouncedHover || activeFocus

    // The ▶ on hover: for an installed game that isn't running (GameLauncherService.quickLaunch)
    readonly property bool _canPlay: stateBadge._state === "installed" && !stateBadge._playing
    // The favourite's bookmark: shoulders curving into the tile's top edge, rounded tails and a notch between them
    // (favButton's sizes). `deepening`: a gradient in place of the plain colour
    component RibbonShape: Shape {
        id: ribbon
        property color fill
        property LinearGradient deepening: null
        readonly property real edgeL: favButton.shoulder
        readonly property real edgeR: favButton.shoulder + favButton.ribbonW
        width: favButton.width; height: favButton.height
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: ribbon.fill
            fillGradient: ribbon.deepening
            startX: 0; startY: 0
            PathArc { x: ribbon.edgeL; y: favButton.shoulder; radiusX: favButton.shoulder; radiusY: favButton.shoulder; direction: PathArc.Clockwise }
            PathLine { x: ribbon.edgeL; y: favButton.ribbonH - favButton.tail }
            PathQuad { x: ribbon.edgeL + favButton.tail; y: favButton.ribbonH - favButton.tail * 0.55; controlX: ribbon.edgeL; controlY: favButton.ribbonH }
            PathLine { x: ribbon.edgeL + favButton.ribbonW / 2; y: favButton.ribbonH - favButton.notch }
            PathLine { x: ribbon.edgeR - favButton.tail; y: favButton.ribbonH - favButton.tail * 0.55 }
            PathQuad { x: ribbon.edgeR; y: favButton.ribbonH - favButton.tail; controlX: ribbon.edgeR; controlY: favButton.ribbonH }
            PathLine { x: ribbon.edgeR; y: favButton.shoulder }
            PathArc { x: favButton.ribbonW + 2 * favButton.shoulder; y: 0; radiusX: favButton.shoulder; radiusY: favButton.shoulder; direction: PathArc.Clockwise }
            PathLine { x: 0; y: 0 }
        }
    }
    // Debounce hover to prevent rapid-fire animation starts when sweeping across tiles
    Timer {
        id: _hoverDebounce
        interval: 35
        onTriggered: root._debouncedHover = true
    }

    onHoveredChanged: {
        if (hovered) {
            _hoverDebounce.restart()
        } else {
            _hoverDebounce.stop()
            root._debouncedHover = false
        }
    }

    // Hover: the tile lifts with a soft dark shadow and a crisp lavender ring just outside it. Not scaled: that
    // resampled the art, a little soft while hovered.
    // (Replaces a lavender drop-shadow haze that bled onto neighbouring tiles.)
    Item {
        // Room inside the slot so the lifted tile and its ring aren't clipped by the list: 8 = the 4 px lift + the
        // 4 px ring, and as much under it, so the shelf sits in the middle of the well
        anchors { fill: parent; topMargin: 8; bottomMargin: 8 }
        transform: Translate {
            y: root.showHoverEffect ? -4 : 0
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        }
        RectangularShadow {
            anchors.fill: cardBackground
            radius: cardBackground.radius
            offset.y: 10
            blur: 22
            spread: -4
            color: Qt.rgba(0, 0, 0, 0.5)
            // Glass: a soft shadow at rest too (as the game page's pieces), deeper as the tile lifts
            opacity: root.showHoverEffect ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        }
        Rectangle { // Focus ring, with a small gap from the tile (the favourite's ribbon follows its fade)
            id: focusRing
            anchors { fill: cardBackground; margins: -4 }
            radius: cardBackground.radius + 4
            color: "transparent"
            border.width: 2
            border.color: Appearance.colors.colPrimary
            opacity: root.showHoverEffect ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } // With the lift
        }
    Rectangle {
        id: cardBackground
        anchors.fill: parent
        color: "transparent"; radius: Appearance.rounding.small; clip: true
        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            z: 1
            acceptedButtons: Qt.LeftButton
            onPressed: root.gamePressed(game)
            onClicked: root.gameLaunched(game)
            cursorShape: Qt.PointingHandCursor
        }
        ClippingRectangle { // Rounded box art without an offscreen layer per tile (a whole library of those)
            anchors.fill: parent
            radius: cardBackground.radius
            color: "transparent"
            Image {
                id: boxArtImage
                anchors.fill: parent
                // Cached: a tile that comes back while typing or scrolling shows its art at once instead of
                // reloading it from disk and fading in. Safe now that every custom cover gets a new file name
                source: {
                    const customArt = GameLauncherService.customArt[game?.id];
                    const _ = GameLauncherService.customArtRevision;
                    if (customArt?.boxArt?.startsWith("/")) return customArt.boxArt;
                    if (game?.boxArt?.startsWith("/")) return game.boxArt;
                    if (GameLauncherService.fallbackToIcons && game?.icon?.startsWith("/")) return game.icon;
                    return "";
                }
                fillMode: Image.PreserveAspectCrop
                // Decode at tile size instead of the art's full resolution (often 600x900+). Based on the
                // width only: the height follows the launcher panel while it animates (details/stats ↔ grid),
                // and a changing sourceSize reloads every tile each frame, which made them flicker
                sourceSize: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(width * 2 * Screen.devicePixelRatio))
                asynchronous: true
                opacity: status === Image.Ready ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.InOutQuad } }
                Rectangle {
                    anchors.fill: parent
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.12)
                    visible: parent.status !== Image.Ready; radius: cardBackground.radius
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        MaterialSymbol {
                            Layout.alignment: Qt.AlignHCenter
                            text: "videogame_asset"
                            iconSize: 44
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: game.name || ""
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.small
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.maximumWidth: root.width - 20
                        }
                    }
                }
            }
        }
        Rectangle { // Glass: the fine edge light round the cover, as round the game page's glass
            visible: boxArtImage.status === Image.Ready
            anchors.fill: parent
            radius: cardBackground.radius
            color: "transparent"
            border { width: 1; color: ColorUtils.transparentize("white", 0.84) }
        }
        // Light bottom shade on hover, just for depth (the name pill below carries the text)
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.4
            radius: cardBackground.radius // clip is rectangular, so match the tile's rounded corners
            opacity: root.showHoverEffect ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: ColorUtils.transparentize("#000000", 0.55) }
            }
        }
        // On hover, the glass piece: the name over its hours and when it was last played, and ▶, which starts it
        TileGlassPiece {
            id: hoverInfoBar
            readonly property real inset: 6
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: inset; rightMargin: inset }
            anchors.bottomMargin: root.showHoverEffect ? inset : -height
            z: 4
            opacity: root.showHoverEffect ? 1.0 : 0.0
            visible: opacity > 0 // Not drawn on a library of tiles at rest
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            name: game?.name ?? ""
            minutes: game?.playtime ?? 0
            lastPlayed: root.showHoverEffect ? (game?.lastPlayed ?? 0) : 0
            showButton: root._canPlay
            onButtonClicked: GameLauncherService.quickLaunch(root.game, () => root.gameLaunched(root.game)) // Asks on its page
        }
        // State badge: playing now, an update waiting, a download running, or mods downloading. Lit as the game page's
        // facts: a capsule tinted in its state's colour, the icon on a solid disc of it with a soft ring, the word in
        // the colour. A download fills it as it goes, with how far in place of the word (beside "Paused" while it
        // waits). Almost solid under the tint, or a cover's logo reads through it
        Rectangle {
            id: stateBadge
            anchors { top: parent.top; left: parent.left; topMargin: 5; leftMargin: 5 }
            z: 10
            width: _stateRow.width + 12
            height: 24
            radius: height / 2
            readonly property color tint: _look?.color ?? Appearance.colors.colSecondary
            // Only a tile that's downloading follows the percentages
            readonly property int percent: !_playing && ["installing", "installPaused", "updating", "updatePaused"].includes(_state)
                ? GameLauncherService.downloadPercent(game) : -1
            readonly property string _state: { const _ = GameLauncherService.games; return GameLauncherService.installState(game); }
            // Running now (GameClips' watcher: however it was started, once its window is up): over the rest
            readonly property bool _playing: !!game && GameClips.gameId === game.id
            readonly property var _look: {
                if (_playing)
                    return { icon: "", text: Translation.tr("Playing"), tip: Translation.tr("Running now · Super+Shift+G for the overlay"), color: Appearance.colors.colPrimary };
                switch (_state) {
                case "updateRequired": return { icon: "downloading", text: Translation.tr("Update"), tip: Translation.tr("Update available"), color: Appearance.colors.colPrimary };
                case "updatePaused":   return { icon: "pause", text: Translation.tr("Paused"), tip: Translation.tr("Update paused"), color: Appearance.colors.colPrimary, paused: true };
                case "installing":     return { icon: "download", text: Translation.tr("Installing"), tip: Translation.tr("Game is installing"), color: Appearance.colors.colSecondary };
                case "installPaused":  return { icon: "pause", text: Translation.tr("Paused"), tip: Translation.tr("Install paused"), color: Appearance.colors.colSecondary, paused: true };
                case "installQueued":  return { icon: "schedule", text: Translation.tr("Queued"), tip: Translation.tr("Waiting in Steam's download queue"), color: Appearance.colors.colSecondary };
                case "updateQueued":   return { icon: "schedule", text: Translation.tr("Update"), tip: Translation.tr("Update queued"), color: Appearance.colors.colPrimary };
                case "updating":       return { icon: "download", text: Translation.tr("Updating"), tip: Translation.tr("Game is updating"), color: Appearance.colors.colSecondary };
                case "installed":
                    if (GameLauncherService.workshopDownloading[game?.id])
                        return { icon: "extension", text: Translation.tr("Mods"), tip: Translation.tr("Workshop mods are downloading"), color: Appearance.colors.colSecondary };
                    if (GameLauncherService.updatedSincePlayed(game)) // Patched since you last played: News has the notes
                        return { icon: "new_releases", text: Translation.tr("Updated"), tip: Translation.tr("Updated since you last played"), color: Appearance.colors.colTertiary };
                }
                return null;
            }
            visible: _look !== null
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.05)
            property bool hovered: stateHoverHandler.hovered // Its tooltip shows on this
            HoverHandler { id: stateHoverHandler }
            Rectangle { // The tint
                anchors.fill: parent
                radius: parent.radius
                color: ColorUtils.transparentize(stateBadge.tint, 0.8)
            }
            Rectangle { // How far the download is: never narrower than its round end
                visible: stateBadge.percent >= 0
                width: parent.height + (parent.width - parent.height) * Math.max(0, stateBadge.percent) / 100
                height: parent.height
                radius: height / 2
                color: ColorUtils.transparentize(stateBadge.tint, Appearance.m3colors.darkmode ? 0.6 : 0.75)
            }
            Row {
                id: _stateRow
                x: 3
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Rectangle { // The disc, with its soft ring
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18; height: 18; radius: 9
                    color: stateBadge.tint
                    Rectangle {
                        anchors.centerIn: parent
                        width: 22; height: 22; radius: 11
                        z: -1
                        color: ColorUtils.transparentize(stateBadge.tint, 0.8)
                    }
                    PlayingDot {
                        anchors.centerIn: parent
                        visible: stateBadge._playing && stateBadge.visible
                        size: 6
                        color: Appearance.colors.colOnPrimary
                    }
                    MaterialSymbol {
                        visible: !stateBadge._playing
                        anchors.centerIn: parent
                        text: stateBadge._look?.icon ?? ""
                        iconSize: 12; fill: 1
                        // On the accent its own "on" colour, on another a deep shade of it (as the facts' discs)
                        color: Qt.colorEqual(stateBadge.tint, Appearance.colors.colPrimary) ? Appearance.colors.colOnPrimary
                            : Appearance.m3colors.darkmode ? Qt.darker(stateBadge.tint, 3.2) : "white"
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: stateBadge.percent < 0 ? stateBadge._look?.text ?? "" // Running: how far in place of the word. Paused: both
                        : stateBadge._look?.paused ? `${stateBadge._look.text} · ${stateBadge.percent} %` : `${stateBadge.percent} %`
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    font.family: Appearance.font.family.numbers
                    font.weight: Font.DemiBold
                    font.variableAxes: ({}) // Not Roboto Flex's tuning
                    font.features: { "tnum": 1 } // Digits keep their width as it counts
                    color: ColorUtils.mix(stateBadge.tint, Appearance.colors.colInk, 0.5)
                }
            }
            StyledToolTip {
                text: stateBadge._look?.tip ?? ""
            }
        }
    }
        Item { // Favourite: a bookmark hanging from the tile's top edge, its shoulders curving into it. At rest a
            // short tab in the grid's own colour, just the star, clear of the logo most covers put across the top;
            // on hover it drops to full length in the accent, reaching up into the ring.
            // Not a favourite: the same plain bookmark on hover, an outline star to click
            id: favButton
            anchors { top: cardBackground.top; topMargin: -reach; right: cardBackground.right; rightMargin: 12 }
            z: 10
            readonly property real shoulder: 6
            readonly property real ribbonW: 24
            readonly property real reach: isFav ? 4 * focusRing.opacity : 0 // A favourite's: up into the ring as it comes in
            readonly property real drop: focusRing.opacity // 0 at rest (a 22 px tab), 1 on hover (32 px)
            readonly property real ribbonH: 22 + 10 * drop + reach
            readonly property real notch: 4 + drop
            readonly property real tail: 3 + drop // How round its tails are
            readonly property real starTop: 2 + 4 * drop + reach
            width: ribbonW + 2 * shoulder; height: ribbonH
            readonly property bool hovered: favMouseArea.containsMouse
            // How full the accent was when the pointer left (it fades from there with the ring)
            property real leaveFrom: 1
            readonly property bool isFav: {
                const _ = GameLauncherService.favoritesSet;
                return game ? _.has(game.id) : false;
            }
            opacity: (isFav || root.showHoverEffect) ? 1.0 : 0.0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Repeater { // A soft shadow once it has dropped: wider and fainter the further down
                model: favButton.drop > 0 ? 2 : 0
                RibbonShape {
                    required property int index
                    x: -index
                    y: 2 + index
                    transform: Scale { xScale: (favButton.width + 2 * index) / favButton.width }
                    fill: Qt.rgba(0, 0, 0, index === 0 ? 0.28 : 0.16)
                    opacity: favButton.drop
                }
            }
            RibbonShape { fill: Appearance.colors.colLayer1 } // The grid's colour: a favourite at rest, or one to click on hover
            Connections {
                target: root
                function onShowHoverEffectChanged() { if (!root.showHoverEffect) favButton.leaveFrom = Math.max(0.01, focusRing.opacity); }
            }
            Item { // On hover the accent fills it from the ring down, step for step with the ring coming in; when the
                // pointer leaves it fades with the ring, from as full as it got
                width: parent.width
                height: parent.height * (root.showHoverEffect ? focusRing.opacity : favButton.leaveFrom)
                opacity: root.showHoverEffect ? 1 : focusRing.opacity / favButton.leaveFrom
                visible: favButton.isFav && height > 0 && opacity > 0
                clip: true
                z: 1
                RibbonShape {
                    fill: Appearance.colors.colPrimary
                    deepening: LinearGradient { // The ring's own accent at the top, darker toward the tails
                        x1: 0; y1: 0; x2: 0; y2: favButton.ribbonH
                        GradientStop { position: 0; color: Appearance.colors.colPrimary }
                        GradientStop { position: 1; color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary, 0.74) }
                    }
                }
                MaterialSymbol { // The star over the accent
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: favButton.starTop }
                    text: "star"; fill: 1; iconSize: starIcon.iconSize
                    color: Appearance.colors.colOnPrimary
                    transform: Scale { // Pops with the star under it
                        origin.x: starIcon.width / 2; origin.y: starIcon.height / 2
                        xScale: starScale.xScale; yScale: starScale.yScale
                    }
                }
            }
            MaterialSymbol {
                id: starIcon
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: favButton.starTop }
                text: "star"
                fill: favButton.isFav ? 1 : 0
                iconSize: Math.round(13 + 4 * favButton.drop)
                color: favButton.isFav || favButton.hovered ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on fill { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                transform: Scale {
                    id: starScale
                    origin.x: starIcon.width / 2
                    origin.y: starIcon.height / 2
                    xScale: 1; yScale: 1
                }
                SequentialAnimation {
                    id: popAnim
                    NumberAnimation { target: starScale; properties: "xScale,yScale"; to: 1.4; duration: 120; easing.type: Easing.OutBack }
                    NumberAnimation { target: starScale; properties: "xScale,yScale"; to: 1.0; duration: 200; easing.type: Easing.OutElastic }
                }
            }
            MouseArea {
                id: favMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (game) {
                        GameLauncherService.toggleFavorite(game.id);
                        popAnim.restart();
                    }
                }
            }
            StyledToolTip {
                text: favButton.isFav ? Translation.tr("Remove from favorites") : Translation.tr("Add to favorites")
            }
        }
    }
}
