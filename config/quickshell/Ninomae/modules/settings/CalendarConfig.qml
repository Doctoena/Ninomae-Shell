import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Settings → Calendar & weather: the weather's options (WeatherSection) at the foot, and above them your CalDAV server (its address, your username and password, all in the keyring), whether it's
 * connected, which of its calendars show in the calendar window, and where new events go, the week's first day and
 * how often it syncs.
 */
ContentPage {
    id: page
    // This Settings window is its own process: the keyring's read here, then the server asked for its calendars
    Component.onCompleted: KeyringStorage.fetchKeyringData()
    function check() {
        if (KeyringStorage.get("calendar", "url") === "") return;
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        // The same days as the window's (it shares what's kept on disk), fetched again for whether it connects
        CalendarService.load(today, new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1), true);
    }
    Connections {
        target: KeyringStorage
        function onLoadedChanged() { if (KeyringStorage.loaded) page.check(); }
        function onSaved(ok) { if (ok && page.changed) { page.changed = false; page.check(); } }
    }
    property bool changed: false // A field's been changed: check again once the keyring has it
    function store(key, value) {
        if (value === KeyringStorage.get("calendar", key)) return;
        changed = true;
        KeyringStorage.set("calendar", key, value);
    }

    readonly property string host: {
        const url = KeyringStorage.get("calendar", "url");
        const m = url.match(/^(?:\w+:\/\/)?([^/:]+)/);
        return m ? m[1] : url;
    }

    ContentSection {
        title: Translation.tr("Calendar server")
        icon: "cloud"
        spacing: 10
        SettingRow { // Where it stands, and Sync now
            text: !CalendarService.setUp || page.host === "" ? Translation.tr("Not connected")
                : CalendarService.syncing && !CalendarService.loadedOnce ? Translation.tr("Connecting to %1").arg(page.host)
                : CalendarService.error !== "" ? Translation.tr("Couldn't connect to %1").arg(page.host)
                : Translation.tr("Connected to %1").arg(page.host)
            description: !CalendarService.setUp || page.host === "" ? Translation.tr("Add your server's address, username and password below")
                : CalendarService.error !== "" ? CalendarService.error
                : CalendarService.loadedOnce ? (CalendarService.calendars.length === 1 ? Translation.tr("1 calendar found")
                                                                                       : Translation.tr("%1 calendars found").arg(CalendarService.calendars.length))
                : ""
            descriptionColor: CalendarService.error !== "" && CalendarService.setUp ? Appearance.colors.colError : undefined
            leading: Rectangle {
                readonly property bool ok: CalendarService.loadedOnce && CalendarService.error === ""
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: ok ? Appearance.colors.colPrimary : Appearance.ink(0.1)
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: parent.ok ? "cloud_done" : "cloud_off"
                    iconSize: 18
                    fill: 1
                    color: parent.ok ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
            RippleButtonWithIcon {
                visible: page.host !== ""
                enabled: !CalendarService.syncing
                materialIcon: "sync"
                mainText: CalendarService.syncing ? Translation.tr("Syncing") : Translation.tr("Sync now")
                onClicked: page.check()
            }
        }
        ContentSubsection {
            title: Translation.tr("Account")
            tooltip: Translation.tr("Kept in your system keyring, not in the shell's settings")
            SettingRow {
                text: Translation.tr("Address")
                description: Translation.tr("Your CalDAV server, like https://cal.example.com/user/")
                SecretChip { // The address too: it's your server's, kept out of the dotfiles
                    secret: false
                    icon: "link"
                    enabled: KeyringStorage.loaded
                    placeholderText: "https://"
                    text: KeyringStorage.get("calendar", "url")
                    onEditingFinished: page.store("url", text.trim())
                }
            }
            SettingRow {
                text: Translation.tr("Username")
                SecretChip {
                    secret: false
                    icon: "person"
                    enabled: KeyringStorage.loaded
                    text: KeyringStorage.get("calendar", "username")
                    onEditingFinished: page.store("username", text.trim())
                }
            }
            SettingRow {
                text: Translation.tr("Password")
                SecretChip { // Hidden until shown
                    enabled: KeyringStorage.loaded
                    text: KeyringStorage.get("calendar", "password")
                    onEditingFinished: page.store("password", text)
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Calendars")
        icon: "event_list"
        spacing: 10
        SettingRow {
            visible: CalendarService.calendars.length === 0
            text: Translation.tr("Your calendars show here")
            description: Translation.tr("Once it's connected, to choose which the calendar window shows")
        }
        Repeater {
            model: CalendarService.calendars
            SettingRow {
                id: calendarRow
                required property var modelData
                text: modelData.name
                description: modelData.readOnly ? Translation.tr("Read only") : ""
                leading: Rectangle {
                    implicitWidth: 14
                    implicitHeight: 14
                    radius: 7
                    color: CalendarService.colourOf(calendarRow.modelData.href)
                }
                StyledSwitch {
                    checked: !CalendarService.hidden.includes(calendarRow.modelData.href)
                    onClicked: CalendarService.setShown(calendarRow.modelData.href, checked)
                }
            }
        }
    }

    ContentSection {
        title: Translation.tr("Options")
        icon: "tune"
        spacing: 10
        ConfigChoiceRow {
            visible: CalendarService.writable.length > 1
            text: Translation.tr("New events go in")
            description: Translation.tr("The calendar chosen first when you add one")
            option: "calendar.defaultCalendar"
            options: CalendarService.writable.map(c => ({ displayName: c.name, value: c.href }))
        }
        ConfigChoiceRow {
            text: Translation.tr("Week starts on")
            option: "calendar.weekStart"
            options: [{ displayName: Translation.tr("Monday"), value: 1 }, { displayName: Translation.tr("Sunday"), value: 0 }]
        }
        ConfigSwitch {
            text: Translation.tr("Next event in the bar")
            option: "calendar.barNext"
            description: Translation.tr("From half an hour before it starts, lit for the last five minutes")
        }
        ConfigSwitch {
            text: Translation.tr("Events in the clock's drop-down")
            option: "calendar.clockEvents"
            description: Translation.tr("What's coming up and your countdowns, under the weather")
        }
        ConfigChoiceRow {
            text: Translation.tr("Sync every")
            description: Translation.tr("While the calendar's open. Opening it syncs too")
            option: "calendar.syncMinutes"
            options: [
                { displayName: Translation.tr("5 min"), value: 5 },
                { displayName: Translation.tr("15 min"), value: 15 },
                { displayName: Translation.tr("1 h"), value: 60 }
            ]
        }
    }
    WeatherSection {}
}
