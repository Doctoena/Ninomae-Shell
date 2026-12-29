import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * The PC's time zone (Settings → Time, calendar & weather). Change opens a search under it: a city or a country, or any
 * smaller place, looked up as the weather's are. When the weather's place is on another time, a row offers that zone.
 * The clock's looks (12 or 24 hours, the date) are the bar's: BarConfig.
 */
ContentSection {
    id: section
    property string now: "" // "America/Edmonton"
    property var zones: [] // scripts/time/zones.py: { id, city, country, code, minutes }
    readonly property var zone: zones.find(z => z.id === now) ?? null
    property bool choosing: false
    property bool failed: false
    readonly property bool busy: setter.running
    property string query: ""
    property var places: [] // Smaller places by that name, when no zone has it
    // The weather's place, when the time there is another
    readonly property var there: Config.options.bar.weather.enable && Weather.locationValid && zone && Weather.zoneId !== ""
        ? zones.find(z => z.id === Weather.zoneId && z.minutes !== zone.minutes) ?? null : null

    readonly property var tiles: {
        const q = plain(query);
        if (q !== "") {
            const found = matches(q), starts = z => plain(z.city).startsWith(q);
            return (found.length > 0 ? [...found.filter(starts), ...found.filter(z => !starts(z))] : places).slice(0, 12);
        }
        // Nothing typed: your country's times, then some round the world
        const near = [];
        for (const z of zones) {
            if (!zone || z.code === "" || z.code !== zone.code || near.some(n => n.minutes === z.minutes)) continue;
            near.push(z.minutes === zone.minutes ? zone : zones.find(o => o.id === "America/Vancouver" && o.code === z.code && o.minutes === z.minutes) ?? z);
        }
        const far = ["America/New_York", "Europe/London", "Europe/Paris", "Asia/Dubai", "Asia/Kolkata", "Asia/Tokyo", "Australia/Sydney", "America/Los_Angeles"]
            .map(id => zones.find(z => z.id === id)).filter(z => z && !near.some(n => n.minutes === z.minutes));
        return [...near.slice(0, 6), ...far].slice(0, near.length > 6 ? 12 : 6);
    }
    function matches(q) { return zones.filter(z => plain(z.city).includes(q) || plain(z.country).startsWith(q) || plain(z.id) === q); }
    function plain(text) { return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[_-]/g, " ").trim().toLowerCase(); }
    function offset(minutes) { // "UTC−6", "UTC+5:30"
        const m = Math.abs(minutes);
        return minutes === 0 ? "UTC" : `UTC${minutes < 0 ? "−" : "+"}${Math.floor(m / 60)}${m % 60 ? ":" + String(m % 60).padStart(2, "0") : ""}`;
    }
    function timeAt(minutes) { // The time there, as this PC's own clock would show it
        const date = DateTime.clock.date;
        return Qt.locale().toString(new Date(date.getTime() + (minutes + date.getTimezoneOffset()) * 60000), DateTime.timeFormat);
    }
    function use(id) {
        if (busy) return;
        failed = false;
        if (id === now) { choosing = false; return; }
        setter.command = ["timedatectl", "set-timezone", id]; // Asks for your password, in the shell's own prompt
        setter.running = true;
    }
    onChoosingChanged: {
        query = "";
        failed = false;
        if (choosing) lister.running = true; // Fresh: the clocks may have gone forward since
    }
    onQueryChanged: {
        places = [];
        finder.running = false;
        lookUp.stop();
        if (query.trim().length > 1 && matches(plain(query)).length === 0) lookUp.restart();
    }

    Process {
        id: lister
        running: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/time/zones.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const found = JSON.parse(text);
                    section.zones = found.zones;
                    section.now = found.now;
                } catch (e) {}
            }
        }
    }
    Process {
        id: setter
        onExited: code => {
            section.failed = code !== 0;
            if (code !== 0) return;
            section.choosing = false;
            lister.running = true;
            DateTime.zoneChanged();
            Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "clock", "zoneChanged"]);
        }
    }
    Timer { id: lookUp; interval: 600; onTriggered: finder.look(section.query.trim()) } // Once you've stopped typing
    Process {
        id: finder
        property string name
        function look(place) {
            name = place;
            command = ["curl", "-sf", "--max-time", "15", `https://geocoding-api.open-meteo.com/v1/search?count=6&name=${encodeURIComponent(place)}`];
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (finder.name !== section.query.trim()) return; // Another since
                try {
                    const towns = (JSON.parse(text).results ?? []).filter(r => (r.feature_code ?? "").startsWith("PPL")); // Not Calgary Zoo
                    section.places = towns.filter(r => r.name === towns[0].name).map(r => {
                        const z = section.zones.find(z => z.id === r.timezone);
                        return z ? { id: z.id, city: r.name, country: [r.admin1, r.country].filter(Boolean).join(", "), minutes: z.minutes } : null;
                    }).filter(Boolean);
                } catch (e) {} // Offline: none found
            }
        }
    }

    title: Translation.tr("Time")
    icon: "schedule"

    SettingRow {
        text: Translation.tr("Time zone")
        description: section.failed ? Translation.tr("It wasn't changed")
            : section.zone ? [section.zone.city, section.offset(section.zone.minutes), section.timeAt(section.zone.minutes)].filter((part, i, all) => all.indexOf(part) === i).join(" · ") : ""
        descriptionColor: section.failed ? Appearance.colors.colError : undefined
        RippleButtonWithIcon {
            enabled: section.zones.length > 0 && !section.busy
            materialIcon: section.choosing ? "close" : "edit"
            mainText: section.choosing ? Translation.tr("Cancel") : Translation.tr("Change")
            onClicked: section.choosing = !section.choosing
        }
    }
    SettingRow {
        visible: section.there !== null && !section.choosing
        text: Translation.tr("Your weather is from another time zone")
        description: section.there ? Translation.tr("It's %1 in %2").arg(section.timeAt(section.there.minutes)).arg(Weather.resolvedCity || section.there.city) : ""
        RippleButtonWithIcon {
            enabled: !section.busy
            materialIcon: "check"
            mainText: Translation.tr("Use its time")
            onClicked: section.use(section.there.id)
        }
    }
    Loader {
        Layout.fillWidth: true
        active: section.choosing
        visible: active
        sourceComponent: ColumnLayout {
            spacing: 0
            ChipField {
                Layout.fillWidth: true
                Layout.margins: 12
                Layout.bottomMargin: 8
                icon: "search"
                pencil: false
                placeholderText: Translation.tr("Search for a city or a country")
                Component.onCompleted: forceActiveFocus()
                onTextEdited: section.query = text
                onAccepted: if (section.query.trim() !== "" && section.tiles.length > 0) section.use(section.tiles[0].id)
            }
            StyledText {
                visible: section.tiles.length === 0
                Layout.leftMargin: 16
                Layout.bottomMargin: 14
                text: lookUp.running || finder.running ? Translation.tr("Searching") : Translation.tr("No place by that name")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtextGlass
            }
            GridLayout {
                id: grid
                visible: section.tiles.length > 0
                Layout.fillWidth: true
                Layout.margins: 12
                Layout.topMargin: 0
                columns: width >= 1000 ? 6 : 3
                columnSpacing: 4
                rowSpacing: 4
                uniformCellWidths: true
                Repeater { // Holds the columns to the same width, however few are found
                    model: grid.columns
                    Item {
                        required property int index
                        Layout.row: 0
                        Layout.column: index
                        Layout.fillWidth: true
                    }
                }
                Repeater {
                    model: section.tiles
                    RippleButton {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool current: modelData.id === section.now
                        Layout.row: 1 + Math.floor(index / grid.columns)
                        Layout.column: index % grid.columns
                        Layout.fillWidth: true
                        implicitWidth: 0
                        implicitHeight: 58
                        padding: 0
                        horizontalPadding: 0
                        enabled: !section.busy
                        buttonRadius: Appearance.rounding.inWell
                        colBackground: current ? Appearance.colors.colLayer3Accent : Appearance.ink(0.04)
                        colBackgroundHover: current ? Appearance.colors.colLayer3AccentHover : Appearance.ink(0.09)
                        onClicked: section.use(modelData.id)
                        contentItem: Item {
                            RowLayout {
                                anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
                                spacing: 8
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: tile.modelData.city
                                        font.weight: Font.DemiBold
                                        color: tile.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: tile.modelData.country || section.offset(tile.modelData.minutes)
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: Appearance.colors.colSubtextGlass
                                    }
                                }
                                StyledText {
                                    text: section.timeAt(tile.modelData.minutes)
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtextGlass
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: tile.current
                                radius: Appearance.rounding.inWell
                                color: "transparent"
                                border { width: 1.5; color: Appearance.colors.colPrimary }
                            }
                        }
                    }
                }
            }
        }
    }
}
