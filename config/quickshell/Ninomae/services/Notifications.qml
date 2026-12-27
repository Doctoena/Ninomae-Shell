pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root
    component Notif: QtObject {
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        property bool popup: false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: root.tidyBody(appName, notification?.body ?? "")
        // What the app sent; `image` is what shows. A Steam friend's notification with only Steam's icon shows
        // the friend's avatar once it's found, or the game they're playing when they aren't (SteamAvatars)
        property string sourceImage: notification?.image ?? ""
        readonly property bool steamIconOnly: appName === "Steam" && sourceImage.startsWith("image://icon/")
        readonly property string playing: steamIconOnly ? (body.match(/^is (?:now )?playing (.+)$/i)?.[1] ?? "") : ""
        readonly property string image: steamIconOnly
            ? (SteamAvatars.paths[SteamAvatars.key(summary, playing)] || sourceImage) : sourceImage
        Component.onCompleted: if (steamIconOnly) SteamAvatars.request(summary, playing)
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        // Command to run when the notification is clicked, sent by apps that want the click to keep
        // working after the shell restarts (the Steam notifications plugin sends ["steam", "steam://…"])
        property var execArgv: root.parseExecArgv(notification?.hints?.["omarchy-exec-argv"])
        property Timer timer
        onNotificationChanged: {
            if (notification === null) {
                root.discardNotification(notificationId);
            }
        }
        Component.onDestruction: timer?.destroy()
    }
    // The "omarchy-exec-argv" hint: a JSON list of strings (program first). Anything else is ignored
    function parseExecArgv(value) {
        if (!value) return null;
        let argv = value;
        if (typeof value === "string") {
            try { argv = JSON.parse(value); } catch (e) { return null; }
        }
        if (!Array.isArray(argv) || argv.length === 0 || !argv.every(a => typeof a === "string" && a.length > 0)) return null;
        return argv;
    }
    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
            "execArgv": notif.execArgv ?? null,
        }
    }
    // Owned by its Notif (destroyed with it), so hovering can stop and restart it any number of times
    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: root.timeoutNotification(notificationId)
    }
    // Saved history is capped; the oldest notifications that aren't showing as popups go first
    readonly property int maxHistory: 200
    // Do not disturb: kept over a shell restart or reload, off again after a reboot (a new Hyprland), like Idle's
    property bool silent: false
    property bool silentRestored: false
    onSilentChanged: if (silentRestored) Persistent.states.notifications.silent = silent
    function restoreSilent() {
        if (!Persistent.ready || silentRestored) return;
        if (!Persistent.isNewHyprlandInstance) root.silent = Persistent.states.notifications.silent;
        else Persistent.states.notifications.silent = root.silent;
        silentRestored = true;
    }
    Connections {
        target: Persistent
        function onReadyChanged() { root.restoreSilent(); }
    }
    // Do not disturb from scripts and keybinds: `qs -c Ninomae ipc call notifications dnd true`
    IpcHandler {
        target: "notifications"
        function dnd(on: bool): void { root.silent = on; }
        function toggleDnd(): void { root.silent = !root.silent; }
        function isDnd(): bool { return root.silent; }
    }
    // Unread: come since you last looked, at the sidebar, which is all of them (markAllRead), or at the app itself
    // (markSeen). Not a friend's "is playing", nor the history from before the shell started. The bell counts them, and
    // the tray's apps step out for theirs
    property double allSeenAt: Date.now()
    property var seenAt: ({}) // By app name
    readonly property var unreadList: list.filter(n => n.time > Math.max(allSeenAt, seenAt[n.appName] ?? 0) && !isEphemeral(n))
    readonly property int unread: unreadList.length
    readonly property var unreadApps: [...new Set(unreadList.map(n => n.appName))]
    function markSeen(appName) {
        root.seenAt = Object.assign({}, root.seenAt, { [appName]: Date.now() });
    }
    property int replyTo: -1 // A pop-up's Reply: the sidebar card with this id takes the typing (NotificationGroup)
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif.popup);
    // Pop-ups held for a while without do not disturb (the screen recorder while it records), not saved
    property bool held: false
    readonly property bool quietGame: Config.options.notifications.quietInGames && GameClips.game !== ""
    function popupInhibited(notification) {
        if ((GlobalStates?.sidebarRightOpen ?? false) || held) return true;
        return (silent || quietGame) && !(Config.options.notifications.urgentAlways && notification.urgency === NotificationUrgency.Critical);
    }
    // Debounce file writes to reduce I/O
    Timer {
        id: saveDebounceTimer
        interval: 500
        repeat: false
        onTriggered: notifFileView.setText(stringifyList(root.list));
    }
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }
    function stringifyList(list) {
        return JSON.stringify(list.map((notif) => notifToJSON(notif)), null, 2);
    }
    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }
    function groupsForList(list) {
        const groups = {};
        list.forEach((notif) => {
            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0
                };
            }
            groups[notif.appName].notifications.push(notif);
            // The group sorts by its newest notification
            groups[notif.appName].time = Math.max(groups[notif.appName].time, notif.time);
        });
        return groups;
    }
    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property var appNameList: appNameListForGroups(root.groupsByAppName)
    property var popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)
    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    property bool loaded: false // The saved history has been read (or there was none)
	NotificationServer {
        id: notifServer
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        inlineReplySupported: true // The sidebar's cards reply in place (NotificationGroup)
        keepOnReload: false
        persistenceSupported: true
        onNotification: (notification) => {
            notification.tracked = true
            // The same notification again (a repeated "Low battery", say) replaces the old one instead
            // of stacking a copy under it
            root.list.filter(n => n.appName === notification.appName && n.summary === notification.summary
                    && n.body === root.tidyBody(notification.appName, notification.body))
                .forEach(n => root.discardNotification(n.notificationId));
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = root.trimmed([...root.list, newNotifObject]);
            if (GlobalStates?.sidebarRightOpen ?? false) root.markAllRead(); // It came in front of you
            // Popup
            if (!root.popupInhibited(notification)) {
                newNotifObject.popup = true;
                if (notification.expireTimeout != 0) {
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": notification.expireTimeout < 0 ? (Config?.options.notifications.timeout ?? 7000) : notification.expireTimeout,
                    });
                }
            }
            saveDebounceTimer.restart();
        }
    }
    // Short-lived news only matters in the moment: dropped from the history a few minutes later
    // (once it isn't showing as a popup). So far, Steam's friend activity ("is playing …", "is now online")
    readonly property int ephemeralLifetime: 5 * 60 * 1000
    // Steam's friend activity as the notifications plugin reads it off Steam's pop-up: the parts joined with " — ",
    // a lone "*" (Steam's mark for a nickname you gave them) among them. "* — is playing — Deadlock" reads
    // "is playing Deadlock"
    function tidyBody(appName, body) {
        if (appName !== "Steam" || !body.includes(" — ")) return body;
        const parts = body.split(" — ").map(p => p.trim()).filter(p => p !== "*" && p !== "");
        return /^is (now )?(playing|in-game)$/i.test(parts[0] ?? "") ? parts.join(" ") : parts.join(" — ");
    }
    function isEphemeral(notif) {
        return notif.appName === "Steam" && /^is (now )?(playing|online|in-game)\b/i.test(notif.body);
    }
    function sweepEphemeral() {
        const cutoff = Date.now() - root.ephemeralLifetime;
        root.list.filter(n => !n.popup && n.time < cutoff && root.isEphemeral(n))
            .forEach(n => root.discardNotification(n.notificationId));
    }
    Timer {
        interval: 60 * 1000
        running: root.list.length > 0
        repeat: true
        onTriggered: root.sweepEphemeral()
    }
    // Removed notifications are destroyed a moment later, once the list's remove animation is done with them
    property var _disposeQueue: []
    function disposeLater(objects) {
        root._disposeQueue = root._disposeQueue.concat(objects);
        disposeTimer.restart();
    }
    Timer {
        id: disposeTimer
        interval: 2000
        onTriggered: {
            const queue = root._disposeQueue;
            root._disposeQueue = [];
            queue.forEach(n => n.destroy());
        }
    }
    // Drops the oldest non-popup notifications past maxHistory (destroying them)
    function trimmed(list) {
        let excess = list.length - root.maxHistory;
        if (excess <= 0) return list;
        const dropped = new Set();
        for (let i = 0; i < list.length && excess > 0; i++) {
            if (list[i].popup) continue;
            dropped.add(list[i]);
            excess--;
        }
        root.disposeLater([...dropped]);
        return list.filter(n => !dropped.has(n));
    }
    function markAllRead() {
        root.allSeenAt = Date.now();
    }
    function discardNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            const [removed] = root.list.splice(index, 1);
            triggerListChange();
            saveDebounceTimer.restart();
            root.disposeLater([removed]);
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
    }
    function discardAllNotifications() {
        const old = root.list;
        root.list = []
        root.disposeLater(old);
        triggerListChange()
        saveDebounceTimer.restart();
        notifServer.trackedNotifications.values.forEach((notif) => {
            notif.dismiss()
        })
    }
    // Pause a popup's countdown while it's hovered (notifications with no timeout have no timer)
    function cancelTimeout(id) {
        root.list.find((notif) => notif.notificationId === id)?.timer?.stop();
    }
    // Resume it when the pointer leaves, with the full timeout again
    function restartTimeout(id) {
        const notif = root.list.find((notif) => notif.notificationId === id);
        if (notif?.popup) notif.timer?.restart();
    }
    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].popup = false;
    }
    function timeoutAll() {
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
    }
    function attemptInvokeAction(id, notifIdentifier) {
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            action.invoke()
        }
        else {
            // The sender is gone (e.g. after a shell restart): fall back to the notification's own
            // click command, if it brought one
            const notif = root.list.find((n) => n.notificationId === id);
            if (notif?.execArgv) Quickshell.execDetached(notif.execArgv);
            else console.warn("[Notifications] Action target not found in server: " + id)
        }
        root.discardNotification(id);
    }
    function triggerListChange() {
        root.list = root.list.slice(0)
    }
    function refresh() {
        notifFileView.reload()
    }
    Component.onCompleted: {
        refresh()
        restoreSilent() // Persistent may be ready already: no signal then
    }
    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            // A damaged file (cut short by a crash, say) starts an empty history instead of breaking
            // notifications until the file is fixed by hand
            let saved = [];
            try {
                saved = JSON.parse(notifFileView.text());
                if (!Array.isArray(saved)) throw new Error("not a list");
            } catch (e) {
                console.warn("[Notifications] Saved history unreadable, starting empty:", e);
                saved = [];
            }
            root.list = root.trimmed(saved.filter(notif => notif && typeof notif === "object").map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    // Actions die with the sender, except "Open" on notifications that carry their own
                    // click command (attemptInvokeAction runs it)
                    "actions": root.parseExecArgv(notif.execArgv) ? [{ "identifier": "exec-argv", "text": Translation.tr("Open") }] : [],
                    "execArgv": root.parseExecArgv(notif.execArgv),
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "body": root.tidyBody(notif.appName, notif.body),
                    "sourceImage": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            }));
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })
            root.idOffset = maxId
            root.sweepEphemeral() // Yesterday's "is playing" shouldn't greet you on login
            root.loaded = true
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                root.list = []
                notifFileView.setText(stringifyList(root.list));
                root.loaded = true
            } else {
                console.warn("[Notifications] Error loading file: " + error)
            }
        }
    }
}
