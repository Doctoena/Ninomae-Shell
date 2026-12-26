import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

/**
 * Settings → Calendar & weather: the weather (WeatherSection), then your calendar. One row says whether your CalDAV
 * server's connected, Connect or Change opens its sign-in under it (address, username and password, all in the
 * keyring). Once it's connected: which of its calendars show, where new events go, where events show and how often
 * it syncs.
 */
ContentPage {
    id: page
    // This Settings window is its own process: the keyring's read here, then the server asked for its calendars
    Component.onCompleted: KeyringStorage.fetchKeyringData()
    Connections {
        target: KeyringStorage
        function onLoadedChanged() { if (KeyringStorage.loaded && page.host !== "") page.check(); }
        function onSaved(ok) { // Signed in or out: asked again, here and in the shell
            if (!page.changed) return;
            page.changed = false;
            if (!ok) { page.notSaved = true; return; }
            page.check();
            Quickshell.execDetached(["qs", "-c", "Ninomae", "ipc", "call", "calendar", "refresh"]);
        }
    }
    Connections {
        target: CalendarService
        function onLastSyncChanged() { if (page.trying) page.trying = page.signingIn = false; } // It worked: the sign-in folds away
        function onErrorChanged() { if (CalendarService.error !== "") page.trying = false; }
    }
    property bool changed: false // The keyring's being saved
    property bool notSaved: false
    property bool signingIn: false // The sign-in's open
    property bool trying: false // Connect's been pressed, no answer yet
    function check() {
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        // The same days as the window's (it shares what's kept on disk), fetched again for whether it connects
        CalendarService.load(today, new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1), true);
    }
    function store(url, username, password) {
        changed = true;
        notSaved = false;
        KeyringStorage.setAll("calendar", { url, username, password });
    }

    readonly property string host: {
        const url = KeyringStorage.get("calendar", "url");
        const m = url.match(/^(?:\w+:\/\/)?([^/:]+)/);
        return m ? m[1] : url;
    }
    // A server's been given, whether it answers or not. While the keyring's being read, what was kept says
    readonly property bool hasServer: KeyringStorage.loaded ? host !== "" : CalendarService.calendars.length > 0
    readonly property bool connected: hasServer && CalendarService.loadedOnce // It's answered, now or before
    readonly property bool failed: host !== "" && CalendarService.error !== "" && CalendarService.setUp
    function syncedAgo(now) {
        if (CalendarService.lastSync <= 0) return "";
        const minutes = Math.floor((now - CalendarService.lastSync) / 60000);
        return minutes < 1 ? Translation.tr("Synced just now") : minutes < 60 ? Translation.tr("Synced %1 min ago").arg(minutes)
            : Translation.tr("Synced %1 h ago").arg(Math.floor(minutes / 60));
    }

    WeatherSection {}

    ContentSection {
        title: Translation.tr("Calendar")
        icon: "calendar_month"
        SettingRow { // Where it stands
            text: !page.hasServer ? Translation.tr("Connect your calendar")
                : page.failed ? Translation.tr("Couldn't connect to %1").arg(page.host)
                : !CalendarService.loadedOnce ? Translation.tr("Connecting to %1").arg(page.host)
                : page.host === "" ? Translation.tr("Connected") : Translation.tr("Connected to %1").arg(page.host)
            description: page.notSaved ? Translation.tr("Your keyring didn't save it, is it unlocked?")
                : !page.hasServer ? Translation.tr("Any that uses CalDAV, like Nextcloud or Radicale")
                : page.failed ? CalendarService.error : page.syncedAgo(DateTime.clock.date.getTime())
            descriptionColor: page.failed || page.notSaved ? Appearance.colors.colError : undefined
            leading: Rectangle {
                readonly property bool ok: page.connected && !page.failed
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: ok ? Appearance.colors.colPrimary : Appearance.ink(0.1)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: parent.ok ? "cloud_done" : page.failed ? "cloud_off" : "calendar_month"
                    iconSize: 18
                    fill: 1
                    color: parent.ok ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
            RippleButtonWithIcon {
                enabled: KeyringStorage.loaded
                materialIcon: page.signingIn ? "close" : page.hasServer ? "edit" : "add_link"
                mainText: page.signingIn ? Translation.tr("Cancel") : page.hasServer ? Translation.tr("Change") : Translation.tr("Connect")
                onClicked: page.signingIn = !page.signingIn
            }
            RippleButtonWithIcon {
                visible: page.host !== "" && !page.signingIn
                enabled: !CalendarService.syncing
                materialIcon: "sync"
                mainText: CalendarService.syncing ? Translation.tr("Syncing") : Translation.tr("Sync now")
                onClicked: page.check()
            }
        }
        ColumnLayout { // Signing in
            id: signIn
            visible: page.signingIn
            readonly property bool filled: addressField.text.trim() !== ""
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            spacing: 8
            onVisibleChanged: if (visible) {
                addressField.text = KeyringStorage.get("calendar", "url");
                usernameField.text = KeyringStorage.get("calendar", "username");
                passwordField.text = KeyringStorage.get("calendar", "password");
                addressField.forceActiveFocus();
            }
            function connect() {
                if (!filled || page.trying) return;
                page.trying = true;
                page.store(addressField.text.trim(), usernameField.text.trim(), passwordField.text);
            }
            Item { implicitHeight: 4 }
            GridLayout {
                Layout.fillWidth: true
                columns: width > 720 ? 3 : 1
                columnSpacing: 8
                rowSpacing: 8
                ChipField {
                    id: addressField
                    Layout.fillWidth: true
                    Layout.preferredWidth: 3
                    icon: "link"
                    pencil: false
                    placeholderText: "https://cal.example.com/user/"
                    onAccepted: usernameField.forceActiveFocus()
                }
                ChipField {
                    id: usernameField
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                    icon: "person"
                    pencil: false
                    placeholderText: Translation.tr("Username")
                    onAccepted: passwordField.forceActiveFocus()
                }
                ChipField {
                    id: passwordField
                    Layout.fillWidth: true
                    Layout.preferredWidth: 2
                    icon: "key"
                    pencil: false
                    echoMode: TextInput.Password
                    placeholderText: Translation.tr("Password")
                    onAccepted: signIn.connect()
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    elide: Text.ElideRight
                    text: Translation.tr("Kept in your system keyring")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtextGlass
                }
                RippleButtonWithIcon {
                    visible: page.host !== ""
                    materialIcon: "link_off"
                    mainText: Translation.tr("Disconnect")
                    onClicked: { page.signingIn = page.trying = false; page.store("", "", ""); }
                }
                RippleButtonWithIcon {
                    enabled: signIn.filled && !page.trying
                    opacity: enabled ? 1 : 0.5
                    materialIcon: "login"
                    mainText: page.trying ? Translation.tr("Connecting") : Translation.tr("Connect")
                    onClicked: signIn.connect()
                }
            }
        }
        SettingRow { // Which calendars show: each in its colour, faded while hidden
            visible: page.connected && CalendarService.calendars.length > 0
            text: Translation.tr("Calendars")
            description: Translation.tr("Click one to hide or show it")
            Flow {
                spacing: 6
                readonly property real needed: { // All on one line
                    let w = 0;
                    for (let i = 0; i < calendarChips.count; i++) w += (calendarChips.itemAt(i)?.implicitWidth ?? 0) + (i > 0 ? spacing : 0);
                    return Math.ceil(w);
                }
                Layout.preferredWidth: Math.min(needed, page.column.width * 0.62)
                Repeater {
                    id: calendarChips
                    model: CalendarService.calendars
                    CalendarChip {
                        required property var modelData
                        calendar: modelData
                    }
                }
            }
        }
        ConfigChoiceRow {
            visible: page.connected && CalendarService.writable.length > 1
            text: Translation.tr("New events go in")
            currentValue: CalendarService.defaultCalendar
            options: CalendarService.writable.map(c => ({ displayName: c.name, value: c.href }))
            onSelected: href => Config.options.calendar.defaultCalendar = href
        }
        ConfigChoiceRow {
            visible: page.connected
            text: Translation.tr("Remind me")
            description: Translation.tr("How long before a new event, change it on any of them")
            option: "calendar.defaultReminder"
            options: [
                { displayName: Translation.tr("Never"), value: -1 },
                { displayName: Translation.tr("10 min"), value: 10 },
                { displayName: Translation.tr("30 min"), value: 30 },
                { displayName: Translation.tr("1 h"), value: 60 }
            ]
        }
        ConfigChoiceRow {
            visible: page.connected
            text: Translation.tr("Next event on the bar")
            description: Translation.tr("How long before it starts")
            currentValue: Config.options.calendar.barNext ? Config.options.calendar.barNextBefore : 0
            options: [
                { displayName: Translation.tr("Off"), value: 0 },
                { displayName: Translation.tr("15 min"), value: 15 },
                { displayName: Translation.tr("30 min"), value: 30 },
                { displayName: Translation.tr("1 h"), value: 60 }
            ]
            onSelected: minutes => {
                if (minutes > 0) Config.options.calendar.barNextBefore = minutes;
                Config.options.calendar.barNext = minutes > 0;
            }
        }
        ConfigSwitch {
            visible: page.connected
            text: Translation.tr("Events under the clock")
            description: Translation.tr("In its drawer, with your countdowns")
            option: "calendar.clockEvents"
        }
        ConfigChoiceRow {
            visible: page.connected
            text: Translation.tr("Sync every")
            description: Translation.tr("Also while it's closed, for your reminders")
            option: "calendar.syncMinutes"
            options: [
                { displayName: Translation.tr("5 min"), value: 5 },
                { displayName: Translation.tr("15 min"), value: 15 },
                { displayName: Translation.tr("1 h"), value: 60 }
            ]
        }
        ConfigChoiceRow {
            text: Translation.tr("Week starts on")
            option: "calendar.weekStart"
            options: [{ displayName: Translation.tr("Monday"), value: 1 }, { displayName: Translation.tr("Sunday"), value: 0 }]
        }
    }

    component CalendarChip: RippleButton {
        id: chip
        property var calendar
        readonly property bool shown: !CalendarService.hidden.includes(calendar.href)
        readonly property color colour: CalendarService.colourOf(calendar.href)
        implicitWidth: chipRow.implicitWidth + 26
        implicitHeight: 32
        padding: 0
        buttonRadius: 16
        colBackground: shown ? ColorUtils.transparentize(colour, 0.76) : Appearance.ink(0.05)
        colBackgroundHover: shown ? ColorUtils.transparentize(colour, 0.66) : Appearance.ink(0.1)
        onClicked: CalendarService.setShown(calendar.href, !shown)
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            border { width: 1; color: chip.shown ? ColorUtils.transparentize(chip.colour, 0.5) : Appearance.ink(0.08) }
        }
        contentItem: Item {
            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 7
                opacity: chip.shown ? 1 : 0.5
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 4.5; color: chip.colour }
                StyledText {
                    width: Math.min(implicitWidth, 220)
                    elide: Text.ElideRight
                    text: chip.calendar.name
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
        StyledToolTip { text: Translation.tr("Read only"); extraVisibleCondition: chip.calendar.readOnly ?? false }
    }
}
