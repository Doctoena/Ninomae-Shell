import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Widgets

/**
 * A Steam game's official news (patch notes, updates, events) in a panel growing up out of the launcher
 * (LauncherTopPanel). Across the top, the selected post's picture (the game's art without one) with its title, date
 * and author on it, on a smooth edge (GlassEdge, as Captures'); click it for the whole picture. In its corners, one
 * glass capsule with the newspaper and All / Updates (the feed narrowed to patch notes, offered when it has both, the
 * pick lit), and the post on Steam and close, a joined pair. On the banner, an update's kind (tinted, a solid disc),
 * the date and who wrote it as one capsule of joined pieces. A post without a picture shows its video's thumbnail
 * instead (▶ Watch video on the banner). Under it, each in a well (GlassWell, as Captures'), the posts as one joined
 * stack (a post with a picture as a wide art piece, the chosen one lit along its foot; patch notes without one as
 * slim rows, the chosen one tinted with a lit edge; each with a dot while New and its date) and the post itself, laid out from blocks
 * (scripts/game-launcher/steam_news.py): its opening paragraph a size up, videos across, headings written in capitals
 * drawn in accent small caps. Its videos play in place (YouTubePlayer: yt-dlp + QtMultimedia; the banner's ▶ Watch video
 * puts its video back at the post's start and plays it there). A long post's sections fold out under it: a timeline filled down to the one being read, each a click away (8
 * rows at most, the rest scrolling to follow). The post is a ListView, so its images load as they scroll into view
 * rather than all at once (some posts have dozens); images that can span the article become banners like Steam's own
 * headers (cropped from the centre; click for the whole one).
 * Posts newer than the last visit are marked New (seen once the panel closes, which also clears the News button's
 * count). ↑/↓ change post, Page Up/Down and Space scroll it, [ / ] the previous / next section, Esc closes.
 */
LauncherTopPanel {
    id: root
    required property var game
    panelWidth: 1240 // As the Achievements: the article's lines stay a readable length
    panelHeight: 640
    clipContent: true

    readonly property var allPosts: GameLauncherService.newsFor === (game?.id ?? "") ? GameLauncherService.news : []
    // "Updates" narrows to patch notes; offered only when the feed has both kinds
    readonly property bool canFilter: allPosts.some(p => p.update) && allPosts.some(p => !p.update)
    readonly property bool updatesOnly: canFilter && (Config.options.gameLauncher.newsUpdatesOnly ?? false)
    readonly property var posts: updatesOnly ? allPosts.filter(p => p.update) : allPosts
    property int selected: 0
    readonly property var post: posts[selected] ?? null
    property real seenAtOpen: 0 // Posts after this are New (newsSeenFor, as it was when the panel opened)
    // Where a picture will be: faint in its well (a solid box showed as a dark patch)
    readonly property color placeholderColor: ColorUtils.transparentize(Appearance.colors.colInk, 0.95)
    // The banner's picture: the post's first. Near its start (often after a line of text) it isn't shown again
    // under it; further down it stays where it is
    readonly property string postArt: firstImage(post)
    // Without one, its first video's thumbnail stands in (the video is then on the banner, not repeated near the start)
    readonly property string postVideo: postArt === "" ? firstVideo(post) : ""
    readonly property var postBlocks: {
        if (!post) return [];
        const i = post.blocks.findIndex(b => b.type === (root.postArt !== "" ? "image" : "video"));
        return asLists(i >= 0 && i <= 2 && !bannerVideoShown ? post.blocks.filter((b, k) => k !== i) : post.blocks);
    }
    // The video playing in the post (YouTubePlayer, in its place), and where it was if it's scrolled out of view
    property string playingUrl: ""
    property real resumeMs: 0
    // The banner's video played: it's put back in the post, at its start, to play there
    property bool bannerVideoShown: false
    function playVideo(url) {
        resumeMs = 0;
        playingUrl = url;
    }
    function playBannerVideo() {
        bannerVideoShown = true;
        playVideo(postVideo);
        Qt.callLater(() => article.positionViewAtBeginning());
    }
    // Notes written as text, every line starting "- ", "• ", "* " or "– " (Deadlock's): a list, as written ones are,
    // the marker dropped. Ones in a row become one list, so they're spaced as points, not paragraphs
    readonly property var _point: /^(\s*(?:<[^>]+>\s*)*)(?:-|•|\*|–)\s+/
    function asLists(blocks) {
        const out = [];
        for (const b of blocks) {
            const lines = b.type === "text" ? b.html.split(/<br\s*\/?>/).filter(l => l.replace(/<[^>]+>/g, "").trim() !== "") : [];
            if (lines.length === 0 || !lines.every(l => _point.test(l))) { out.push(b); continue; }
            const items = lines.map(l => l.replace(_point, "$1"));
            const last = out[out.length - 1];
            if (last?.fromText) last.items = last.items.concat(items);
            else out.push({ type: "list", items: items, fromText: true });
        }
        return out;
    }
    // A heading written in capitals (no lower case): drawn in small caps from its lower case, quieter and narrower
    function allCaps(html) { const t = (html ?? "").replace(/<[^>]+>/g, ""); return /[A-Z]/.test(t) && !/[a-z]/.test(t); }
    function firstImage(p) { return GameLauncherService.newsFirstImage(p); }
    function firstVideo(p) { return p?.blocks.find(b => b.type === "video")?.url ?? ""; }
    // A YouTube video's thumbnail: maxresdefault (not every video has one: hqdefault then), mqdefault (small, 16:9)
    function videoThumb(url, size) {
        const m = /[?&]v=([\w-]+)/.exec(url ?? "");
        return m ? `https://i.ytimg.com/vi/${m[1]}/${size}.jpg` : "";
    }

    // The article: the post's blocks, then a button to it on Steam
    readonly property var articleModel: post ? postBlocks.concat(post.url ? [{ type: "end", url: post.url }] : []) : []
    // Its sections, for a long post (3+): each heading's text, where it is in the article and how many changes are
    // under it (list points, and lines starting "- ", "• " or "* ": some write their notes as text). Only the top
    // level of headings, and the one under it while the top has fewer than three: many posts nest two or three
    // levels, 18-27 headings in all, so sub-headings stay inside their section (their changes in its count)
    readonly property var sections: {
        const heads = articleModel.filter(b => b.type === "heading");
        if (heads.length < 3) return [];
        const top = Math.min(...heads.map(b => b.level));
        const depth = heads.filter(b => b.level === top).length >= 3 ? top : top + 1;
        const out = [];
        articleModel.forEach((b, i) => {
            if (b.type === "heading" && b.level <= depth) out.push({ name: b.html.replace(/<[^>]+>/g, ""), index: i, count: 0 });
            else if (out.length > 0) out[out.length - 1].count += changesIn(b);
        });
        return out.length >= 3 ? out : [];
    }
    function changesIn(block) {
        if (block.type === "list") return block.items.length;
        if (block.type !== "text") return 0;
        return block.html.split(/<br\s*\/?>/).filter(line => /^\s*(?:-|•|\*|–)\s/.test(line.replace(/<[^>]+>/g, ""))).length;
    }
    // The one being read: the last heading at or above the article's top (the last one once it's scrolled to the end)
    property int currentSection: -1
    // A section jumped to: current, and kept at the top while the article glides there and the pictures above it
    // load and change height (they'd push it down a section or so), until it's scrolled by hand or a moment passes
    property int heldSection: -1
    function updateCurrentSection() {
        if (heldSection >= 0) return;
        if (sections.length === 0) { currentSection = -1; return; }
        if (article.atYEnd && !article.atYBeginning) { currentSection = sections.length - 1; return; }
        const top = article.indexAt(article.width / 2, article.contentY + 8);
        if (top < 0) return; // Between two blocks: stays as it was
        let found = -1;
        for (let k = 0; k < sections.length && sections[k].index <= top; k++) found = k;
        currentSection = found;
    }
    // A section, or a screen further, scrolled to smoothly. Where a section starts is found by placing the article
    // there; it then goes back and glides
    function showSection(k) {
        if (k < 0 || k >= sections.length) return;
        articleScroll.stop();
        heldSection = k;
        currentSection = k;
        const from = article.contentY;
        article.positionViewAtIndex(sections[k].index, ListView.Beginning);
        glideArticle(from, article.contentY);
    }
    function scrollArticleBy(dy) {
        releaseSection();
        const maxY = article.originY + Math.max(0, article.contentHeight - article.height);
        glideArticle(article.contentY, Math.max(article.originY, Math.min(article.contentY + dy, maxY)));
    }
    function glideArticle(from, to) {
        article.contentY = from;
        articleScroll.from = from;
        articleScroll.to = to;
        articleScroll.start();
    }
    function holdSection() {
        if (heldSection < 0 || heldSection >= sections.length || articleScroll.running) return;
        article.positionViewAtIndex(sections[heldSection].index, ListView.Beginning);
    }
    function releaseSection() {
        articleScroll.stop();
        heldSection = -1;
    }
    NumberAnimation {
        id: articleScroll
        target: article
        property: "contentY"
        duration: 260
        easing.type: Easing.OutCubic
        onFinished: if (root.heldSection >= 0) { // Placed exactly (heights above may have settled), then held a moment
            root.holdSection();
            holdTimer.restart();
        }
    }
    Timer { id: holdTimer; interval: 1500; onTriggered: root.heldSection = -1 }
    // The chosen post in view with its sections, once they've folded out
    onSelectedChanged: listFollow.restart()
    onSectionsChanged: { // Also once its news has loaded
        updateCurrentSection();
        listFollow.restart();
    }
    Timer {
        id: listFollow
        interval: 30
        onTriggered: { // Contained, and clear of the list's faded edges
            postList.positionViewAtIndex(root.selected, ListView.Contain);
            const item = postList.itemAtIndex(root.selected);
            if (!item) return;
            const fade = 20;
            const maxY = postList.originY + Math.max(0, postList.contentHeight - postList.height);
            const below = item.y + item.height - (postList.contentY + postList.height - fade);
            if (below > 0) postList.contentY = Math.min(postList.contentY + below, maxY);
            else if (item.y < postList.contentY + fade) postList.contentY = Math.max(postList.originY, item.y - fade);
        }
    }
    onShownChanged: {
        if (shown) {
            seenAtOpen = GameLauncherService.newsSeenFor(game?.id ?? "");
            selected = 0;
            GameLauncherService.loadNews(game);
        } else {
            markSeen();
            playingUrl = ""; // Closing stops it
        }
    }
    // Also when the launcher closes with the panel still up (the page goes away without it closing)
    Component.onDestruction: if (shown) markSeen()
    function markSeen() {
        if (allPosts.length > 0) GameLauncherService.markNewsSeen(game.id, Math.max(...allPosts.map(p => p.date)));
        GameLauncherService.markBuildSeen(game); // Its patch notes read: the Updated badge goes
    }
    onUpdatesOnlyChanged: selected = 0
    // A newly shown post starts at its title (the first row of the article)
    onPostChanged: {
        postBanner.thumbFallback = false;
        playingUrl = "";
        bannerVideoShown = false;
        if (post) GameLauncherService.loadNewsArt(post.blocks.filter(b => b.type === "image").map(b => b.url)); // Its article's
        releaseSection();
        Qt.callLater(() => article.positionViewAtBeginning());
    }
    function handleKey(key) {
        if (key === Qt.Key_Escape) { closeRequested(); return true; }
        if (key === Qt.Key_Down) { selected = Math.min(posts.length - 1, selected + 1); return true; }
        if (key === Qt.Key_Up) { selected = Math.max(0, selected - 1); return true; }
        if (key === Qt.Key_PageDown || key === Qt.Key_PageUp || key === Qt.Key_Space) { // The post, most of a screen at a time
            scrollArticleBy((key === Qt.Key_PageUp ? -1 : 1) * article.height * 0.85);
            return true;
        }
        if ((key === Qt.Key_BracketRight || key === Qt.Key_BracketLeft) && sections.length > 0) {
            showSection(key === Qt.Key_BracketRight ? currentSection + 1 : Math.max(0, currentSection - 1));
            return true;
        }
        return key === Qt.Key_Left || key === Qt.Key_Right; // Don't leave the page from under the panel
    }
    // "Nov 4", with the year only when it isn't this year's
    function formatDate(seconds) {
        if (seconds <= 0) return "";
        const d = new Date(seconds * 1000);
        return Qt.formatDate(d, d.getFullYear() === new Date().getFullYear() ? "MMM d" : "MMM d, yyyy");
    }

    // ── The post's picture across the top, its title on it ──
    ClippingRectangle {
        id: postBanner
        property bool thumbFallback: false // The video has no maxresdefault thumbnail
        // The post's picture as kept on disk (GameLauncherService.newsPicture: "" while it's made)
        readonly property string picture: root.postArt !== "" ? GameLauncherService.newsPicture(root.postArt, "large")
            : (root.postVideo !== "" ? root.videoThumb(root.postVideo, thumbFallback ? "hqdefault" : "maxresdefault") : "")
            || GameLauncherService.bannerArt(root.game)
        anchors { top: parent.top; topMargin: 12; left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12 }
        height: 140
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer3
        visible: root.post !== null
        Image {
            anchors.fill: parent
            source: postBanner.picture
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 1600 // A fixed size: posts often link 4K images (from the web, when a copy couldn't be made)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            onStatusChanged: if (status === Image.Error && root.postArt === "" && root.postVideo !== "") postBanner.thumbFallback = true
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: postBanner.picture === "" && root.postArt === "" // Not while its picture is on its way
            text: "newspaper"
            iconSize: 40
            color: Appearance.colors.colSubtext
        }
        Rectangle { // Shade for the title, from a fifth of the way down
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.2; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 1) }
                GradientStop { position: 1; color: ColorUtils.transparentize(Appearance.colors.colArtShade, 0.08) }
            }
        }
        MouseArea { // The whole picture, uncropped, in the browser (or the video it's from)
            anchors.fill: parent
            enabled: root.postArt !== "" || root.postVideo !== ""
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.postArt === "") root.playBannerVideo(); // Its video, played in the post
                else StringUtils.openWebLink(root.postArt); // Written by the game's developers
            }
        }
        Column {
            anchors { left: parent.left; leftMargin: 22; right: parent.right; rightMargin: watchVideo.visible ? watchVideo.width + 34 : 22; bottom: parent.bottom; bottomMargin: 14 }
            spacing: 2
            Row {
                spacing: 8
                NewDot { visible: (root.post?.date ?? 0) > root.seenAtOpen; color: Appearance.colors.colArtAccent }
                Row { // The kind (an update: tinted, its disc solid), the date and who wrote it: one capsule of joined pieces
                    id: postFacts
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    readonly property bool isUpdate: root.post?.update ?? false
                    readonly property var words: [root.formatDate(root.post?.date ?? 0), root.post?.author ?? ""].filter(s => s)
                    Rectangle {
                        visible: postFacts.isUpdate
                        width: kindRow.implicitWidth + 16; height: 28
                        topLeftRadius: height / 2; bottomLeftRadius: height / 2
                        topRightRadius: postFacts.words.length > 0 ? 5 : height / 2; bottomRightRadius: topRightRadius
                        color: ColorUtils.transparentize(Appearance.colors.colArtAccent, 0.75)
                        Row {
                            id: kindRow
                            x: 3; anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22; height: 22; radius: 11
                                color: Appearance.colors.colArtAccent
                                Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; z: -1; color: ColorUtils.transparentize(Appearance.colors.colArtAccent, 0.8) }
                                MaterialSymbol { anchors.centerIn: parent; text: "build"; iconSize: 13; fill: 1; color: Appearance.colors.colOnPrimary }
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Translation.tr("Update")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.DemiBold
                                color: ColorUtils.mix(Appearance.colors.colArtAccent, "white", 0.5)
                            }
                        }
                    }
                    Repeater {
                        model: postFacts.words
                        Rectangle { // Dark pieces on the art: the date bold, who wrote it quieter
                            required property string modelData
                            required property int index
                            readonly property real leftR: index === 0 && !postFacts.isUpdate ? height / 2 : 5
                            readonly property real rightR: index === postFacts.words.length - 1 ? height / 2 : 5
                            width: factText.implicitWidth + 20; height: 28
                            topLeftRadius: leftR; bottomLeftRadius: leftR; topRightRadius: rightR; bottomRightRadius: rightR
                            color: ColorUtils.transparentize("black", 0.55)
                            StyledText {
                                id: factText
                                anchors.centerIn: parent
                                text: parent.modelData
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: parent.index === 0 ? Font.DemiBold : Font.Normal
                                color: parent.index === 0 ? Appearance.colors.colOnArt : ColorUtils.transparentize(Appearance.colors.colOnArt, 0.2)
                            }
                        }
                    }
                }
            }
            StyledText {
                width: parent.width
                text: root.post?.title ?? ""
                font.family: Appearance.font.family.title
                font.pixelSize: 26
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnArt
                elide: Text.ElideRight
            }
        }
        RippleButton { // The video whose thumbnail this is, in its bottom-right corner
            id: watchVideo
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 }
            visible: root.postVideo !== ""
            focusPolicy: Qt.NoFocus // The page keeps the keys
            height: 36
            width: watchRow.implicitWidth + 26
            buttonRadius: Appearance.rounding.segment + 4
            colBackground: root.glassOverArt
            colBackgroundHover: root.glassOverArtHover
            colRipple: Appearance.colors.colLayer3Active
            onClicked: root.playBannerVideo()
            contentItem: Item {
                Row {
                    id: watchRow
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "play_arrow"; iconSize: 20; fill: 1; color: Appearance.colors.colOnLayer0 }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("Watch video")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }
    }
    GlassEdge { anchors.fill: postBanner; radius: postBanner.radius; visible: postBanner.visible }
    // Over its top-left corner, when the feed has both kinds: the newspaper, then All / Updates, joined as the pieces
    // on the art's other corner (on its own, the newspaper was only a decoration over the art)
    Row {
        anchors { top: postBanner.top; topMargin: 10; left: postBanner.left; leftMargin: 10 }
        visible: postBanner.visible && root.canFilter
        spacing: 2
        Rectangle {
            width: 42; height: 38
            topLeftRadius: height / 2; bottomLeftRadius: height / 2; topRightRadius: 5; bottomRightRadius: 5
            color: root.glassOverArt
            MaterialSymbol { anchors.centerIn: parent; text: "newspaper"; iconSize: 19; fill: 1; color: Appearance.colors.colOnLayer0 }
        }
        FilterTab { label: Translation.tr("All"); on: !root.updatesOnly; onClicked: Config.options.gameLauncher.newsUpdatesOnly = false }
        FilterTab { last: true; label: Translation.tr("Updates"); on: root.updatesOnly; onClicked: Config.options.gameLauncher.newsUpdatesOnly = true }
    }
    // Over its top-right corner: the post on Steam and close
    Row { // Joined, as dark pieces on the art (as the Downloads banner's)
        anchors { top: postBanner.top; topMargin: 10; right: postBanner.right; rightMargin: 10 }
        spacing: 2
        SheetIconButton {
            id: openOnSteam
            grouped: false
            width: 42; height: 38
            buttonRadius: height / 2
            buttonRadiusRight: 5
            visible: (root.post?.url ?? "") !== ""
            iconName: "open_in_new"
            tip: Translation.tr("Open on Steam")
            colBackground: root.glassOverArt
            colBackgroundHover: root.glassOverArtHover
            onClicked: StringUtils.openWebLink(root.post.url)
        }
        SheetIconButton {
            grouped: false
            width: 42; height: 38
            buttonRadius: height / 2
            buttonRadiusLeft: openOnSteam.visible ? 5 : -1
            iconName: "close"
            tip: Translation.tr("Close")
            colBackground: root.glassOverArt
            colBackgroundHover: root.glassOverArtHover
            onClicked: root.closeRequested()
        }
    }
    // ── The wells: the posts on the left, the post on the right ──
    GlassWell {
        id: listWell
        anchors { top: postBanner.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 12; left: parent.left; leftMargin: 12 }
        width: 280 + 12
        visible: root.post !== null
    }
    GlassWell {
        id: articleWell
        anchors { top: listWell.top; bottom: listWell.bottom; left: listWell.right; leftMargin: 12; right: parent.right; rightMargin: 12 }
        visible: root.post !== null
    }

    // ── Posts: one-line glass capsules in their well, the chosen one lit ──
    ListView {
        id: postList
        anchors { fill: listWell; margins: 6 }
        clip: true
        // Its edges fade into the well while there's more to scroll to (a coloured fade showed as a dark band).
        // Only while it can scroll: a list that fits needs no layer
        layer.enabled: !(atYBeginning && atYEnd)
        layer.effect: ScrollFadeMask { topActive: !postList.atYBeginning; bottomActive: !postList.atYEnd }
        spacing: 2 // One joined stack, round only at its top and foot
        boundsBehavior: Flickable.StopAtBounds
        model: root.posts
        delegate: Column {
            id: postItem
            required property var modelData
            required property int index
            width: postList.width
            spacing: 2
            Item { // A piece of the stack: a post with a picture as a wide art piece, the rest (patch notes) slim rows
                id: postRow
                readonly property var modelData: postItem.modelData
                readonly property int index: postItem.index
                readonly property bool current: root.selected === index
                readonly property bool joined: current && root.sections.length > 0 // Its sections under it
                readonly property bool isNew: modelData.date > root.seenAtOpen
                readonly property string art: root.firstImage(modelData)
                readonly property string picture: art !== "" ? GameLauncherService.newsPicture(art, "large")
                    : root.videoThumb(root.firstVideo(modelData), current ? "hqdefault" : "mqdefault")
                readonly property bool pictured: picture !== ""
                readonly property real topR: index === 0 ? 14 : 5
                readonly property real footR: index === postList.count - 1 && !joined ? 14 : 5
                width: postList.width
                height: pictured ? 78 : 44
                HoverHandler { id: postHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.selected = postRow.index }
                Rectangle { // Slim: plain, the chosen one tinted with a lit edge
                    visible: !postRow.pictured
                    anchors.fill: parent
                    topLeftRadius: postRow.topR; topRightRadius: postRow.topR
                    bottomLeftRadius: postRow.footR; bottomRightRadius: postRow.footR
                    color: postRow.current ? ColorUtils.transparentize(Appearance.colors.colPrimary, postHover.hovered ? 0.74 : 0.8)
                        : Appearance.ink(postHover.hovered ? 0.09 : 0.05)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Rectangle {
                        visible: postRow.current
                        y: 10; width: 3; height: parent.height - 20; radius: 1.5
                        color: Appearance.colors.colPrimary
                    }
                }
                ClippingRectangle { // Pictured: its picture across, darkened under the words; the chosen one lit at its foot
                    visible: postRow.pictured
                    anchors.fill: parent
                    topLeftRadius: postRow.topR; topRightRadius: postRow.topR
                    bottomLeftRadius: postRow.footR; bottomRightRadius: postRow.footR
                    color: "#100e14"
                    Image {
                        anchors.fill: parent
                        source: postRow.picture
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 640 // Fixed: from the web, posts link images up to 4K
                        opacity: status === Image.Ready ? (postRow.current || postHover.hovered ? 1 : 0.8) : 0
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.1; color: ColorUtils.transparentize("#0d0b11", 0.9) }
                            GradientStop { position: 1; color: ColorUtils.transparentize("#0d0b11", 0.15) }
                        }
                    }
                    Rectangle {
                        visible: postRow.current
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 3
                        color: Appearance.colors.colPrimary
                    }
                }
                Row { // The title, a dot before it while it's New; its date at the right end
                    anchors { left: parent.left; leftMargin: 14; right: postDate.left; rightMargin: 10 }
                    anchors.verticalCenter: postRow.pictured ? undefined : parent.verticalCenter
                    anchors.bottom: postRow.pictured ? parent.bottom : undefined
                    anchors.bottomMargin: 11
                    spacing: 7
                    Rectangle {
                        visible: postRow.isNew
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: Appearance.colors.colPrimary
                    }
                    StyledText {
                        width: parent.width - (postRow.isNew ? 13 : 0)
                        text: postRow.modelData.title
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: postRow.current ? Font.DemiBold : Font.Medium
                        color: postRow.pictured ? "white"
                            : postRow.current ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colInk, 0.4) : Appearance.colors.colOnLayer0
                        elide: Text.ElideRight
                    }
                }
                StyledText {
                    id: postDate
                    anchors { right: parent.right; rightMargin: 12 }
                    anchors.verticalCenter: postRow.pictured ? undefined : parent.verticalCenter
                    anchors.bottom: postRow.pictured ? parent.bottom : undefined
                    anchors.bottomMargin: 12
                    text: root.formatDate(postRow.modelData.date)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: postRow.pictured ? "#c9c2d6" : postRow.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
            }
            Item { // A long post's sections, in a card under it while it's shown: a timeline filled down to the one being read
                id: nest
                readonly property real rowStep: 30 // A row and the gap under it
                readonly property real lineX: 23
                readonly property int maxRows: 8 // More scroll, following the one being read
                visible: postRow.joined
                width: postList.width
                height: visible ? sectionList.height + 8 : 0
                ListView {
                    id: sectionList
                    y: 4
                    width: parent.width
                    height: Math.min(count, nest.maxRows) * nest.rowStep - spacing
                    spacing: nest.rowStep - 28
                    clip: true
                    interactive: count > nest.maxRows
                    boundsBehavior: Flickable.StopAtBounds
                    model: nest.visible ? root.sections : []
                    // Its edges fade while there's more (only while it can scroll: no layer otherwise)
                    layer.enabled: interactive
                    layer.effect: ScrollFadeMask { topActive: !sectionList.atYBeginning; bottomActive: !sectionList.atYEnd }
                    Connections { // The one being read kept in the middle: read above, ahead below (clear of the fades)
                        target: root
                        function onCurrentSectionChanged() {
                            if (sectionList.interactive && root.currentSection >= 0 && root.currentSection < sectionList.count)
                                sectionList.positionViewAtIndex(root.currentSection, ListView.Center);
                        }
                    }
                    delegate: Item {
                        id: sectionRow
                        required property var modelData
                        required property int index
                        readonly property bool reading: root.currentSection === index
                        readonly property bool read: index < root.currentSection
                        width: sectionList.width
                        height: 28
                        Rectangle { // The line on to the next one, filled once this one's read
                            visible: sectionRow.index < sectionList.count - 1
                            x: nest.lineX; y: 14
                            width: 2; height: nest.rowStep
                            color: sectionRow.read ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colInk, 0.9)
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                        Rectangle { // Its dot: filled once read, ringed while it's read, hollow ahead
                            x: nest.lineX + 1 - width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: sectionRow.reading ? 12 : 8
                            height: width
                            radius: width / 2
                            color: sectionRow.reading ? Appearance.colors.colPrimary
                                : sectionRow.read ? Appearance.colors.colSubtext : Appearance.colors.colLayer3Accent
                            border.width: sectionRow.reading ? 3 : sectionRow.read ? 0 : 1.5
                            border.color: sectionRow.reading ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.65) : ColorUtils.transparentize(Appearance.colors.colInk, 0.7)
                        }
                        Rectangle {
                            x: 34
                            width: parent.width - 40
                            height: parent.height
                            radius: Appearance.rounding.segment - 1
                            color: sectionRow.reading ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.84) : ColorUtils.transparentize(Appearance.colors.colPrimary, 1)
                            Behavior on color { ColorAnimation { duration: 150 } }
                            HoverHandler { id: sectionHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: root.showSection(sectionRow.index) }
                            StyledText {
                                id: sectionName
                                anchors { left: parent.left; leftMargin: 10; right: sectionCount.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                readonly property bool caps: root.allCaps(sectionRow.modelData.name)
                                text: caps ? sectionRow.modelData.name.toLowerCase() : sectionRow.modelData.name
                                textFormat: Text.StyledText // Entities (&amp;) as their characters
                                font.capitalization: caps ? Font.SmallCaps : Font.MixedCase
                                font.letterSpacing: caps ? 0.5 : 0
                                font.pixelSize: caps ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.smallie
                                font.weight: sectionRow.reading ? Font.DemiBold : Font.Medium
                                color: sectionRow.reading ? Appearance.colors.colPrimary
                                    : sectionRow.read ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer0
                                elide: Text.ElideRight
                            }
                            StyledText {
                                id: sectionCount
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                visible: sectionRow.modelData.count > 0
                                text: String(sectionRow.modelData.count)
                                font.pixelSize: Appearance.font.pixelSize.smallest + 1
                                font.family: Appearance.font.family.numbers
                                font.variableAxes: Appearance.font.variableAxes.numbersRegular
                                color: sectionRow.reading ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                            Item { // The hover line, under the name
                                x: sectionName.x
                                width: Math.min(sectionName.implicitWidth, sectionName.width)
                                height: parent.height
                                HoverLine { inset: 0; anchors.bottomMargin: 3; shown: sectionHover.hovered && !sectionRow.reading }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── The selected post ──
    ListView {
        id: article
        anchors { fill: articleWell; topMargin: 14; bottomMargin: 8; leftMargin: 20; rightMargin: 20 }
        clip: true
        layer.enabled: !(atYBeginning && atYEnd) && root.playingUrl === "" // As the list's. Not under a video playing: it'd redraw the whole post every frame
        layer.effect: ScrollFadeMask { topActive: !article.atYBeginning; bottomActive: !article.atYEnd }
        spacing: 12
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 600 // A little ahead, not the whole post
        visible: root.post !== null
        model: root.articleModel // It ends on a button to the post on Steam
        onContentYChanged: root.updateCurrentSection()
        onContentHeightChanged: root.holdSection()
        onOriginYChanged: root.holdSection()
        onMovingChanged: if (moving) root.releaseSection() // Scrolled by hand: no gliding or holding against it
        delegate: Loader {
            id: block
            required property var modelData
            required property int index
            width: article.width
            sourceComponent: modelData.type === "heading" ? headingBlock
                : modelData.type === "image" ? imageBlock
                : modelData.type === "list" ? listBlock
                : modelData.type === "video" ? videoBlock
                : modelData.type === "rule" ? ruleBlock
                : modelData.type === "end" ? endBlock
                : textBlock
            Component {
                id: textBlock
                PostText { // The opening paragraph a size up and brighter, as a lead
                    readonly property bool lead: block.index === 0
                    text: block.modelData.html
                    font.pixelSize: lead ? Appearance.font.pixelSize.large : Appearance.font.pixelSize.small
                    color: lead ? Appearance.colors.colOnLayer0 : Appearance.colors.colOnLayer1
                    bottomPadding: lead ? 6 : 0
                }
            }
            Component {
                id: headingBlock
                Item { // An accent bar at its first line
                    implicitHeight: headingText.implicitHeight
                    Rectangle {
                        y: headingText.topPadding + 2
                        width: 3; height: headingText.font.pixelSize
                        radius: 2
                        color: Appearance.colors.colPrimary
                    }
                    PostText {
                        id: headingText
                        x: 12; width: parent.width - 12
                        topPadding: 6
                        readonly property bool caps: root.allCaps(block.modelData.html)
                        text: caps ? block.modelData.html.toLowerCase() : block.modelData.html
                        font.capitalization: caps ? Font.SmallCaps : Font.MixedCase
                        font.letterSpacing: caps ? 0.6 : 0
                        font.pixelSize: caps || block.modelData.level === 1 ? Appearance.font.pixelSize.larger : Appearance.font.pixelSize.large
                        font.weight: caps ? Font.Bold : Font.DemiBold
                        color: caps ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                    }
                }
            }
            Component {
                id: imageBlock
                Item {
                    id: imageItem
                    // Wide enough to span the article: a banner, full width and at most 3.3:1 (the shape of
                    // Steam's header banners), cropped from the centre; already-wide ones aren't cropped.
                    // Smaller ones (icons) stay at their own size
                    readonly property real bannerAspect: 3.3
                    readonly property bool ready: img.status === Image.Ready && img.implicitHeight > 0
                    readonly property real aspect: ready ? img.implicitWidth / img.implicitHeight : bannerAspect
                    readonly property bool banner: !ready || img.implicitWidth >= width * 0.75
                    readonly property real shownWidth: banner ? width : img.implicitWidth
                    implicitHeight: Math.round(shownWidth / Math.max(aspect, banner ? bannerAspect : 0))
                    ClippingRectangle { // Rounded as the shell's tiles; the placeholder until it's loaded
                        width: parent.shownWidth; height: parent.height
                        radius: Appearance.rounding.normal
                        color: img.status === Image.Ready ? "transparent" : root.placeholderColor
                        Image {
                            id: img
                            anchors.fill: parent
                            source: GameLauncherService.newsPicture(block.modelData.url, "large")
                            fillMode: imageItem.banner ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                            asynchronous: true
                            sourceSize.width: 1400 // About the panel's width; posts often link 4K images
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            MouseArea { // The whole image, uncropped, in the browser
                                anchors.fill: parent
                                enabled: img.status === Image.Ready
                                cursorShape: Qt.PointingHandCursor
                                onClicked: StringUtils.openWebLink(block.modelData.url) // Written by the game's developers
                            }
                        }
                        MaterialSymbol {
                            visible: img.status !== Image.Ready
                            anchors.centerIn: parent
                            text: img.status === Image.Error ? "broken_image" : "image"
                            iconSize: 22
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
            Component {
                id: listBlock
                Column {
                    spacing: 4
                    Repeater {
                        model: block.modelData.items
                        Row {
                            required property var modelData
                            width: block.width
                            spacing: 10
                            StyledText { // Same size and line height as the text: on its first line
                                width: 10
                                text: "•"; color: Appearance.colors.colPrimary
                                font.pixelSize: Appearance.font.pixelSize.small; lineHeight: 1.25
                            }
                            PostText { width: block.width - 20; text: modelData }
                        }
                    }
                }
            }
            Component {
                id: videoBlock
                Item { // The video's own thumbnail, a glass ▶ on it: a click plays it here (YouTubePlayer)
                    id: videoItem
                    readonly property bool playing: root.playingUrl === block.modelData.url
                    implicitHeight: Math.round(width * 9 / 16) // Across the post, as the pictures
                    Loader {
                        anchors.fill: parent
                        active: videoItem.playing
                        sourceComponent: YouTubePlayer {
                            url: block.modelData.url
                            poster: videoImage.source
                            startAt: root.resumeMs
                            // Scrolled out of view (the post's blocks are made as they show): back where it was
                            Component.onDestruction: if (root.playingUrl === url) root.resumeMs = position
                        }
                    }
                    ClippingRectangle {
                        id: videoPicture
                        visible: !videoItem.playing
                        property bool fallback: false // No maxresdefault thumbnail
                        width: parent.width
                        height: parent.height
                        radius: Appearance.rounding.normal
                        color: videoImage.status === Image.Ready ? "transparent" : root.placeholderColor
                        Image {
                            id: videoImage
                            anchors.fill: parent
                            source: root.videoThumb(block.modelData.url, videoPicture.fallback ? "hqdefault" : "maxresdefault")
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 1280
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            onStatusChanged: if (status === Image.Error) videoPicture.fallback = true
                        }
                        Rectangle { anchors.fill: parent; color: ColorUtils.transparentize("black", 0.82) }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 64; height: 64
                            radius: 22
                            color: videoHover.hovered ? root.glassOverArtHover : root.glassOverArt
                            border { width: 1; color: ColorUtils.transparentize("white", 0.88) }
                            MaterialSymbol { anchors.centerIn: parent; text: "play_arrow"; iconSize: 34; fill: 1; color: Appearance.colors.colOnLayer0 }
                        }
                        Rectangle { // Where it plays
                            anchors { left: parent.left; bottom: parent.bottom; margins: 12 }
                            width: siteLabel.implicitWidth + 20; height: 28
                            radius: Appearance.rounding.segment
                            color: root.glassOverArt
                            StyledText {
                                id: siteLabel
                                anchors.centerIn: parent
                                text: "YouTube"
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                        Rim { radius: videoPicture.radius }
                        HoverHandler { id: videoHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.playVideo(block.modelData.url) }
                    }
                }
            }
            Component {
                id: endBlock
                Item {
                    implicitHeight: 52
                    PostButton {
                        anchors.bottom: parent.bottom
                        symbol: "open_in_new"; label: Translation.tr("Open on Steam"); url: block.modelData.url
                    }
                }
            }
            Component {
                id: ruleBlock
                Item {
                    implicitHeight: 4 // A break, without a line (the glass has none)
                }
            }
        }
    }

    SheetEmptyState {
        anchors.centerIn: parent
        visible: root.posts.length === 0
        icon: GameLauncherService.newsLoading ? "hourglass_empty" : GameLauncherService.newsError ? "wifi_off" : "newspaper"
        text: GameLauncherService.newsLoading ? Translation.tr("Loading news…")
            : GameLauncherService.newsError ? Translation.tr("Couldn't load the news") : Translation.tr("No news yet")
        hint: GameLauncherService.newsLoading ? ""
            : GameLauncherService.newsError ? Translation.tr("Check your connection and try again")
            : Translation.tr("The developer hasn't posted any announcements")
    }

    // A fine rim round a picture, as the glass's edges
    component Rim: Rectangle {
        anchors.fill: parent
        color: "transparent"
        border { width: 1; color: ColorUtils.transparentize("white", 0.88) }
    }

    // New: a small accent dot
    component NewDot: Rectangle {
        property real size: 6
        anchors.verticalCenter: parent.verticalCenter
        width: size; height: size; radius: size / 2
        color: Appearance.colors.colPrimary
    }

    // The post on Steam, at its end: a part in the well, its icon on an accent squircle, the name beside it
    component PostButton: RippleButton {
        property string symbol
        property string label
        property string url
        height: 36
        width: buttonRow.implicitWidth + 18
        buttonRadius: Appearance.rounding.small
        colBackground: ColorUtils.transparentize(Appearance.colors.colWindowGlassCard, 1)
        colBackgroundHover: Appearance.colors.colWindowGlassCard
        colRipple: Appearance.colors.colWindowGlassCardHover
        onClicked: StringUtils.openWebLink(url)
        contentItem: Item {
            Row {
                id: buttonRow
                x: 3; anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Rectangle {
                    width: 30; height: 30
                    radius: Appearance.rounding.segment
                    color: Appearance.colors.colLayer3Accent
                    MaterialSymbol { anchors.centerIn: parent; text: symbol; iconSize: 18; fill: 1; color: Appearance.colors.colPrimary }
                }
                StyledText { anchors.verticalCenter: parent.verticalCenter; text: label; font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.Medium; color: Appearance.colors.colOnLayer1 }
            }
        }
    }

    // Body text: wraps, links open in the browser
    component PostText: StyledText {
        width: parent ? parent.width : 0
        textFormat: Text.StyledText
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnLayer1
        linkColor: Appearance.colors.colPrimary
        lineHeight: 1.25
        onLinkActivated: link => StringUtils.openWebLink(link)
        HoverHandler { cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
    }
    // All / Updates over the art: a joined piece, tinted in the accent while it's the one showing
    component FilterTab: RippleButton {
        id: tab
        property bool last: false
        property string label
        property bool on: false
        focusPolicy: Qt.NoFocus // The page keeps the keys
        implicitWidth: tabText.implicitWidth + 30
        implicitHeight: 38
        padding: 0; horizontalPadding: 0
        buttonRadius: 5
        buttonRadiusRight: last ? height / 2 : 5
        colBackground: on ? ColorUtils.mix(Appearance.colors.colPrimary, root.glassOverArt, 0.36) : root.glassOverArt
        colBackgroundHover: on ? ColorUtils.mix(Appearance.colors.colPrimary, root.glassOverArt, 0.44) : root.glassOverArtHover
        colRipple: Appearance.colors.colLayer3Active
        contentItem: StyledText {
            id: tabText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: tab.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: tab.on ? Font.DemiBold : Font.Medium
            color: tab.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
        }
    }
}
