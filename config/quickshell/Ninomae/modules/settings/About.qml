import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
ContentPage {
    id: page
    // Read once when the page opens: versions, and what this computer is
    property var info: ({})
    Process {
        running: true
        command: ["bash", "-c", `
            echo "hyprland=$(hyprctl version -j 2>/dev/null | jq -r .version)"
            echo "quickshell=$(qs --version 2>/dev/null | grep -o 'Quickshell [0-9.]*' | cut -d' ' -f2)"
            echo "matugen=$(matugen --version 2>/dev/null | cut -d' ' -f2)"
            echo "host=$(cat /etc/hostname 2>/dev/null)"
            echo "model=$(cat /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name 2>/dev/null | paste -sd' ')"
            echo "cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/(R)//g; s/(TM)//g; s/ CPU//; s/ @.*//; s/^ *//')"
            echo "gpu=$(lspci 2>/dev/null | grep -Ei 'vga|3d' | sed -E 's/.*\\[(.*)\\].*/\\1/' | paste -sd'|')"
            echo "memory=$(awk '/MemTotal/ { printf "%.0f GB", $2 / 1024 / 1024 }' /proc/meminfo)"
            echo "kernel=$(uname -r)"
            echo "os=$(. /etc/os-release 2>/dev/null; echo "$PRETTY_NAME")"
            echo "ninomae=$(git -C "$1" log -1 --format='%h|%cs' 2>/dev/null)"
        `, "about-info", Directories.dotfiles]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0) out[line.slice(0, i)] = line.slice(i + 1).trim();
                }
                page.info = out;
            }
        }
    }

    // A fact about this computer: icon, what it is, the value
    component InfoRow: RowLayout {
        id: infoRow
        required property string icon
        required property string label
        required property string value
        visible: value !== ""
        Layout.fillWidth: true
        spacing: 12
        Rectangle {
            implicitWidth: 34
            implicitHeight: 34
            radius: Appearance.rounding.segment
            color: page.glass ? ColorUtils.transparentize(Appearance.colors.colOnLayer3, 0.9) : Appearance.m3colors.m3surfaceContainerHigh
            MaterialSymbol {
                anchors.centerIn: parent
                text: infoRow.icon
                iconSize: 18
                color: Appearance.colors.colPrimary
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                text: infoRow.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                text: infoRow.value
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
        }
    }
    // The shell's version: the last change in the dotfiles folder ("28ca6d0", its date)
    readonly property var version: {
        const [hash, date] = (page.info.ninomae ?? "").split("|");
        return hash ? { hash, date } : null;
    }
    // Updates: fetch the repo and count the changes you don't have. Quiet once when the page opens, again on Check
    property string updateState: "checking" // checking, latest, behind, failed
    property int behind: 0
    function checkUpdates() {
        if (updateProc.running) return;
        page.updateState = "checking";
        updateProc.running = true;
    }
    Process {
        id: updateProc
        running: page.version !== null
        command: ["bash", "-c", 'cd "$1" && timeout 20 git fetch -q && git rev-list --count HEAD..@{u}', "check-updates", Directories.dotfiles]
        stdout: StdioCollector { id: updateOut }
        onExited: exitCode => {
            page.behind = parseInt(updateOut.text) || 0;
            page.updateState = exitCode !== 0 ? "failed" : page.behind > 0 ? "behind" : "latest";
        }
    }
    function update() { // A terminal runs `ninomae update` (it may ask for your password for new packages)
        const terminal = (Config.options.apps?.terminal ?? "kitty -1").split(" ");
        Quickshell.execDetached([...terminal, "-e", "bash", "-c",
            '"$1/install.sh" --update; echo; read -rp "Press Enter to close"', "ninomae-update", Directories.dotfiles]);
    }

    // Everything on this page as text, for a bug report or a question
    property bool copied: false
    function copyInfo() {
        const i = page.info;
        Quickshell.clipboardText = [
            page.version ? `Ninomae ${page.version.hash} (${page.version.date})` : "Ninomae",
            `OS: ${i.os || SystemInfo.distroName}`,
            `Kernel: ${i.kernel ?? ""}`,
            `Device: ${i.model ?? ""}`,
            `CPU: ${i.cpu ?? ""}`,
            `GPU: ${(i.gpu ?? "").split("|").filter(x => x).join(" + ")}`,
            `Memory: ${i.memory ?? ""}`,
            `Hyprland ${i.hyprland ?? "?"}, Quickshell ${i.quickshell ?? "?"}, matugen ${i.matugen ?? "?"}`
        ].join("\n");
        page.copied = true;
        copiedTimer.restart();
    }
    Timer { id: copiedTimer; interval: 1500; onTriggered: page.copied = false }

    // A small glass chip, as the settings' buttons: a version, or a link when it has a url
    component Chip: Item {
        id: chip
        property string icon
        property string text
        property var url: null // A link's: hidden while it's empty (a distro without that page)
        visible: text !== "" && url !== ""
        implicitWidth: chipRow.implicitWidth + 22
        implicitHeight: 30
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Appearance.ink(chipHover.hovered ? 0.09 : 0.04)
            Behavior on color { ColorAnimation { duration: 120 } }
            GlassFinish { radius: parent.radius; hovered: chipHover.hovered }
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
        HoverHandler { id: chipHover; enabled: !!chip.url; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: !!chip.url; onTapped: Qt.openUrlExternally(chip.url) }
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
                    color: Appearance.colors.colSubtext
                }
                Flow { // The versions
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 6
                    Chip { icon: "commit"; text: page.version ? `Ninomae ${page.version.hash}` : "" }
                    Chip { icon: "desktop_windows"; text: page.info.hyprland ? `Hyprland ${page.info.hyprland}` : "" }
                    Chip { icon: "deployed_code"; text: page.info.quickshell ? `Quickshell ${page.info.quickshell}` : "" }
                    Chip { icon: "palette"; text: page.info.matugen ? `matugen ${page.info.matugen}` : "" }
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
                        mainText: Translation.tr("Open the dotfiles folder")
                        onClicked: Qt.openUrlExternally(`file://${Directories.dotfiles}`)
                    }
                }
            }
        }
    }

    // ── Updates ──
    ContentSection {
        visible: page.version !== null // Not a git checkout: nothing to compare with
        title: Translation.tr("Updates")
        icon: "system_update"
        SettingRow {
            text: page.updateState === "behind"
                ? (page.behind === 1 ? Translation.tr("1 update") : Translation.tr("%1 updates").arg(page.behind))
                : page.updateState === "latest" ? Translation.tr("Up to date")
                : page.updateState === "failed" ? Translation.tr("Couldn't check")
                : Translation.tr("Checking")
            description: {
                const yours = page.version ? Translation.tr("Yours is from %1 (%2)").arg(new Date(`${page.version.date}T12:00`).toLocaleDateString(Qt.locale(), "d MMMM yyyy")).arg(page.version.hash) : "";
                if (page.updateState === "failed") return Translation.tr("GitHub couldn't be reached. %1").arg(yours);
                if (page.updateState === "behind") return Translation.tr("%1. Updating keeps your settings").arg(yours);
                return yours;
            }
            descriptionColor: page.updateState === "failed" ? Appearance.colors.colError : undefined
            RippleButtonWithIcon {
                visible: page.updateState !== "behind"
                enabled: page.updateState !== "checking"
                materialIcon: "refresh"
                mainText: Translation.tr("Check")
                onClicked: page.checkUpdates()
            }
            RippleButton { // Behind: Update, in the accent (the one that does the thing)
                visible: page.updateState === "behind"
                implicitHeight: 38
                horizontalPadding: 14
                buttonRadius: height / 2
                toggled: true
                colBackgroundToggled: Appearance.colors.colPrimary
                colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                colRippleToggled: Appearance.colors.colPrimaryActive
                onClicked: page.update()
                contentItem: Row {
                    spacing: 6
                    MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "download"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnPrimary }
                    StyledText { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Update"); font.pixelSize: Appearance.font.pixelSize.small; font.weight: Font.DemiBold; color: Appearance.colors.colOnPrimary }
                }
            }
        }
    }

    // ── This computer ──
    ContentSection {
        title: Translation.tr("This computer")
        icon: "computer"
        spacing: 14
        SettingsCard {
            RowLayout { // The distro
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 16
                IconImage {
                    implicitSize: 52
                    source: SystemInfo.logo ? Quickshell.iconPath(SystemInfo.logo) : "" // Read from os-release a moment after start
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    StyledText {
                        text: SystemInfo.distroName
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer1
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 6
                        Chip { icon: "language"; text: Translation.tr("Website"); url: SystemInfo.homeUrl.replace(/^\[.*\]\((.*)\)$/, "$1") }
                        Chip { icon: "menu_book"; text: Translation.tr("Documentation"); url: SystemInfo.documentationUrl }
                        Chip { icon: "help"; text: Translation.tr("Help"); url: SystemInfo.supportUrl }
                        Chip { icon: "bug_report"; text: Translation.tr("Report a bug"); url: SystemInfo.bugReportUrl }
                        Chip { icon: "shield"; text: Translation.tr("Privacy"); url: SystemInfo.privacyPolicyUrl }
                    }
                }
                RippleButtonWithIcon {
                    Layout.alignment: Qt.AlignTop
                    materialIcon: page.copied ? "check" : "content_copy"
                    mainText: page.copied ? Translation.tr("Copied") : Translation.tr("Copy system info")
                    onClicked: page.copyInfo()
                    StyledToolTip { text: Translation.tr("The versions and this computer as text, for a bug report or a question") }
                }
            }
            GridLayout { // The hardware, in two columns
                Layout.fillWidth: true
                Layout.leftMargin: 4
                columns: width >= 700 ? 2 : 1
                columnSpacing: 24
                rowSpacing: 12
                uniformCellWidths: true
                InfoRow { icon: "laptop_chromebook"; label: Translation.tr("Device"); value: [page.info.model, page.info.host ? `(${page.info.host})` : ""].filter(x => x).join(" ") }
                InfoRow { icon: "memory"; label: Translation.tr("Processor"); value: page.info.cpu ?? "" }
                InfoRow { icon: "developer_board"; label: Translation.tr("Graphics"); value: (page.info.gpu ?? "").split("|").filter(x => x).join(" + ") }
                InfoRow { icon: "memory_alt"; label: Translation.tr("Memory"); value: page.info.memory ?? "" }
                InfoRow { icon: "terminal"; label: Translation.tr("Kernel"); value: page.info.kernel ?? "" }
                InfoRow { icon: "schedule"; label: Translation.tr("Up for"); value: DateTime.uptime }
            }
        }
    }

    // ── Credits ──
    ContentSection {
        title: Translation.tr("Built on")
        icon: "deployed_code"
        spacing: 6
        SettingsCard {
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 6
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("illogical-impulse by end-4, the starting point, with ideas from Caelestia")
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
                Chip { icon: "code"; text: "illogical-impulse"; url: "https://github.com/end-4/dots-hyprland" }
                Chip { icon: "code"; text: "Caelestia"; url: "https://github.com/caelestia-dots/shell" }
                Chip { icon: "code"; text: "Quickshell"; url: "https://quickshell.org" }
            }
        }
    }
}
