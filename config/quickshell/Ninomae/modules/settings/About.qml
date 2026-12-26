import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
// Settings → About: the shell, its updates beside what this computer is, and what it's built on
ContentPage {
    id: page
    readonly property alias updates: updates
    readonly property bool wide: width >= 1100
    // Read once when the page opens: versions, and what this computer is
    property var info: ({})
    Process {
        running: true
        command: ["python3", "-IS", Quickshell.shellPath("scripts/settings/computer.py"), Directories.dotfiles]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text); } catch (e) {} } }
    }
    // The shell's version: the last change in the dotfiles folder ("28ca6d0", its date)
    readonly property var version: page.info.shell?.hash ? page.info.shell : null
    readonly property var facts: { // This computer's tiles
        const i = page.info;
        if (!i.processor) return [];
        const list = (what, extra) => [what, ...extra.filter(e => e)].join(", ");
        const card = i.graphics[0], screen = i.screens[0], cut = i.kernel.indexOf("-");
        const on = new Date(i.booted * 1000), clock = Qt.locale().toString(on, Config.options.time.format);
        const sameDay = on.toDateString() === new Date(DateTime.clock.date).toDateString();
        return [
            { symbol: "memory", name: i.processor.name, line: list(Translation.tr("Processor"), [i.processor.cores > 0 ? Translation.tr("%1 cores").arg(i.processor.cores) : ""]) },
            { symbol: "developer_board", name: card?.name ?? "", line: list(Translation.tr("Graphics"), [card?.memory ? `${card.memory} GB` : ""]),
                more: i.graphics.length > 1 ? i.graphics.map(g => g.name).join("\n") : "" },
            { symbol: "memory_alt", name: Translation.tr("%1 GB memory").arg(i.memory.size), line: Translation.tr("%1 GB in use").arg(Math.round(i.memory.used)), level: i.memory.part },
            { symbol: "hard_drive", name: i.storage.size >= 1000 ? Translation.tr("%1 TB storage").arg(+(i.storage.size / 1000).toFixed(1)) : Translation.tr("%1 GB storage").arg(i.storage.size),
                line: Translation.tr("%1 GB free").arg(i.storage.free), level: i.storage.part },
            { symbol: "monitor", name: screen ? screen.name || Translation.tr("Built-in screen") : "", line: screen ? list(`${screen.width} × ${screen.height}`, [`${screen.rate} Hz`, i.screens.length > 1 ? Translation.tr("%1 more").arg(i.screens.length - 1) : ""]) : "",
                more: i.screens.length > 1 ? i.screens.map(s => `${s.name || Translation.tr("Built-in screen")}: ${s.width} × ${s.height}, ${s.rate} Hz`).join("\n") : "" },
            { symbol: i.computer.laptop ? "laptop_chromebook" : "computer", name: i.computer.name || i.computer.host, line: list(Translation.tr("This computer"), [i.computer.name ? i.computer.host : ""]) },
            { symbol: "terminal", name: Translation.tr("Kernel %1").arg(cut > 0 ? i.kernel.slice(0, cut) : i.kernel), line: cut > 0 ? i.kernel.slice(cut + 1) : "" },
            { symbol: "schedule", name: Translation.tr("On for %1").arg(DateTime.uptime), line: Translation.tr("Since %1").arg(sameDay ? clock : `${on.toLocaleDateString(Qt.locale(), "d MMMM")}, ${clock}`) }
        ].filter(f => f.name !== "");
    }
    // Everything on this page as text, for a bug report or a question
    property bool copied: false
    function copyInfo() {
        const i = page.info;
        Quickshell.clipboardText = [
            page.version ? `Ninomae ${page.version.hash} (${page.version.date})` : "Ninomae",
            `OS: ${SystemInfo.distroName}`,
            `Kernel: ${i.kernel ?? ""}`,
            `Computer: ${i.computer?.name ?? ""}`,
            `CPU: ${i.processor?.name ?? ""}`,
            `GPU: ${(i.graphics ?? []).map(g => g.name).join(" + ")}`,
            `Memory: ${i.memory?.size ?? "?"} GB`,
            `Screens: ${(i.screens ?? []).map(s => `${s.width}x${s.height}@${s.rate}`).join(", ")}`,
            `Hyprland ${i.hyprland || "?"}, Quickshell ${i.quickshell || "?"}, matugen ${i.matugen || "?"}`
        ].join("\n");
        page.copied = true;
        copiedTimer.restart();
    }
    Timer { id: copiedTimer; interval: 1500; onTriggered: page.copied = false }

    // A small glass chip, as the settings' buttons: a version
    component Chip: Item {
        id: chip
        property string icon
        property string text
        visible: text !== ""
        implicitWidth: chipRow.implicitWidth + 22
        implicitHeight: 30
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Appearance.ink(0.07)
        }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: chip.icon; iconSize: 15; color: Appearance.colors.colPrimary }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
        }
    }

    // ── Ninomae: the wallpaper as a banner, the name, versions and the shell's buttons ──
    ClippingRectangle {
        id: banner
        Layout.fillWidth: true
        implicitHeight: Math.max(190, bannerRow.implicitHeight + 48)
        radius: Appearance.rounding.large
        // Glass: the picture fades into the well's dark, as the launcher's art banners
        readonly property color fade: page.glass ? ColorUtils.transparentize(Appearance.m3colors.m3background, 0.3) : Appearance.m3colors.m3surfaceContainer
        color: fade
        border { width: page.glass ? 1 : 0; color: ColorUtils.transparentize(Appearance.colors.colInk, 0.9) }
        StyledImage {
            anchors.fill: parent
            source: Config.wallpaperPath
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1280
            asynchronous: true
        }
        Rectangle { // Fades the wallpaper into the card on the left, so the text reads
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: banner.fade }
                GradientStop { position: 0.45; color: Qt.alpha(banner.fade, banner.fade.a * 0.85) }
                GradientStop { position: 1.0; color: Qt.alpha(banner.fade, banner.fade.a * 0.15) }
            }
        }
        RowLayout {
            id: bannerRow
            anchors { fill: parent; margins: 24 }
            spacing: 20
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 72
                implicitHeight: 72
                radius: Appearance.rounding.large
                color: Appearance.colors.colPrimary
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "widgets"
                    iconSize: 40
                    fill: 1
                    color: Appearance.colors.colOnPrimary
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                spacing: 6
                StyledText {
                    text: "Ninomae"
                    font.pixelSize: Appearance.font.pixelSize.hugeass
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                }
                StyledText { // Wraps, so a narrow window keeps the buttons beside it inside the banner
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Translation.tr("A Quickshell desktop, coloured by your wallpaper")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtextGlass
                }
                Flow { // The versions
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6
                    Chip { icon: "commit"; text: page.version ? new Date(`${page.version.date}T12:00`).toLocaleDateString(Qt.locale(), "d MMMM yyyy") : "" }
                    Chip { icon: "desktop_windows"; text: page.info.hyprland ? `Hyprland ${page.info.hyprland}` : "" }
                    Chip { icon: "deployed_code"; text: page.info.quickshell ? `Quickshell ${page.info.quickshell}` : "" }
                }
                Flow { // The shell's buttons
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    spacing: 8
                    RippleButtonWithIcon {
                        materialIcon: "restart_alt"
                        mainText: Translation.tr("Restart the shell")
                        onClicked: Quickshell.execDetached([`${Quickshell.env("HOME")}/.config/hypr/hyprland/scripts/restart_shell.sh`])
                        StyledToolTip { text: Translation.tr("If something looks stuck. Same as Super+Ctrl+R") }
                    }
                    RippleButtonWithIcon {
                        materialIcon: "waving_hand"
                        mainText: Translation.tr("Run setup again")
                        onClicked: Quickshell.execDetached([Quickshell.shellPath("scripts/open-welcome.sh")])
                    }
                    RippleButtonWithIcon {
                        materialIcon: "folder_open"
                        mainText: Translation.tr("Open its folder")
                        onClicked: Qt.openUrlExternally(`file://${Directories.dotfiles}`)
                    }
                    RippleButtonWithIcon {
                        visible: (page.info.shell?.page ?? "") !== ""
                        materialIcon: "code"
                        mainText: page.info.shell?.page.includes("github.com") ? "GitHub" : Translation.tr("Its page")
                        onClicked: Qt.openUrlExternally(page.info.shell.page)
                    }
                }
            }
        }
    }

    component Tiles: GridLayout {
        Layout.fillWidth: true
        columnSpacing: 4
        rowSpacing: 4
        uniformCellWidths: true
    }

    GridLayout { // Updates and this computer, side by side when there's room
        Layout.fillWidth: true
        columns: page.wide && updates.visible ? 2 : 1
        columnSpacing: 14
        rowSpacing: 14
        uniformCellWidths: true
        UpdatesSection {
            id: updates
            visible: page.version !== null
            version: page.version
        }
        ContentSection {
            title: Translation.tr("This computer")
            icon: "computer"
            SettingsCard {
                padding: 10
                RowLayout { // The distro
                    Layout.fillWidth: true
                    Layout.minimumHeight: 52
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    spacing: 14
                    IconImage {
                        implicitSize: 44
                        source: SystemInfo.logo ? Quickshell.iconPath(SystemInfo.logo) : "" // Read from os-release a moment after start
                    }
                    RowText { // "Fedora Linux 45 (Forty Five)"
                        readonly property var parts: SystemInfo.distroName.match(/^(.*?)\s*\((.+)\)$/)
                        text: parts?.[1] ?? SystemInfo.distroName
                        description: parts?.[2] ?? ""
                    }
                    RippleButtonWithIcon {
                        materialIcon: page.copied ? "check" : "content_copy"
                        mainText: page.copied ? Translation.tr("Copied") : Translation.tr("Copy")
                        onClicked: page.copyInfo()
                        StyledToolTip { text: Translation.tr("The versions and this computer as text, for a bug report or a question") }
                    }
                }
                Tiles {
                    columns: page.wide && !updates.visible ? 4 : page.width >= 560 ? 2 : 1
                    Repeater {
                        model: page.facts.length // By number: the clock's tick mustn't make them again
                        FactTile {
                            required property int index
                            readonly property var it: page.facts[index] ?? {}
                            symbol: it.symbol ?? ""
                            name: it.name ?? ""
                            line: it.line ?? ""
                            more: it.more ?? ""
                            level: it.level ?? -1
                        }
                    }
                }
            }
        }
    }
    Loader {
        Layout.fillWidth: true
        Layout.topMargin: 14 // As a section's own, which a Loader leaves out
        active: updates.showAll && updates.hasMore
        visible: active
        sourceComponent: ChangesSection { updates: page.updates }
    }

    ContentSection {
        title: Translation.tr("Built on")
        icon: "deployed_code"
        SettingsCard {
            padding: 10
            Tiles {
                columns: page.wide ? 4 : page.width >= 560 ? 2 : 1
                FactTile { symbol: "flag"; name: "illogical-impulse"; line: Translation.tr("By end-4. Where this began"); url: "https://github.com/end-4/dots-hyprland" }
                FactTile { symbol: "lightbulb"; name: "Caelestia"; line: Translation.tr("Ideas for drawers and motion"); url: "https://github.com/caelestia-dots/shell" }
                FactTile { symbol: "deployed_code"; name: "Quickshell"; line: Translation.tr("What the shell is written in"); url: "https://quickshell.org" }
                FactTile { symbol: "desktop_windows"; name: "Hyprland"; line: Translation.tr("Windows, workspaces and animations"); url: "https://hypr.land" }
            }
        }
    }
}
