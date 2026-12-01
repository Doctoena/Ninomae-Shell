pragma Singleton
import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io
Singleton {
    id: root
    property string firstRunFilePath: `${Directories.state}/user/first_run.txt`
    property string defaultWallpaperPath: FileUtils.trimFileProtocol(`${Directories.assetsPath}/images/default_wallpaper.png`)
    property string welcomeQmlPath: FileUtils.trimFileProtocol(Quickshell.shellPath("welcome.qml"))
    function load() {
        firstRunFileView.reload()
    }
    function handleFirstRun() {
        // Only when no wallpaper is set yet: install.sh already picks one (and generates its colours),
        // and replacing it here undid that on the first login
        if ((Config.options?.background?.wallpaperPath ?? "") === "")
            Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, root.defaultWallpaperPath])
        // Once a login (the runtime folder is emptied when you log out), not again when the shell restarts or reloads
        Quickshell.execDetached(["sh", "-c", 'm="${XDG_RUNTIME_DIR:-/tmp}/ninomae-welcome-shown"; [ -e "$m" ] || { : > "$m"; exec qs -n -p "$1"; }', "welcome", root.welcomeQmlPath])
    }
    // Written by the welcome window once setup is finished or skipped: until then it opens at every login
    FileView {
        printErrors: false
        id: firstRunFileView
        path: Qt.resolvedUrl(firstRunFilePath)
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound) {
                root.handleFirstRun()
            }
        }
    }
}
