<div align="center">

<img src="assets/readme/banner-3.webp" alt="Ninomae: a Fedora + Hyprland desktop that colours itself from your wallpaper" width="100%">

<br>

A frosted-glass shell built on [Quickshell](https://quickshell.org), a game launcher that can take over from Steam,<br>
and settings that apply the moment you change them.

![Fedora](https://img.shields.io/badge/Fedora-8b5cf6?style=flat-square&logo=fedora&logoColor=white)
![Hyprland 0.57](https://img.shields.io/badge/Hyprland-0.57-8b5cf6?style=flat-square&logo=hyprland&logoColor=white)
![Quickshell 0.3](https://img.shields.io/badge/Quickshell-0.3-8b5cf6?style=flat-square&logo=qt&logoColor=white)
![kitty + fish](https://img.shields.io/badge/kitty-fish-8b5cf6?style=flat-square&logo=gnometerminal&logoColor=white)
![Licence GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-8b5cf6?style=flat-square)

**[Tour](#tour)** · **[Install](#install)** · **[Getting around](#getting-around)** · **[Gaming](#gaming)** · **[Colours](#colours)** · **[Help](#help)**

</div>

<br>

## Tour

<sub>Keys are for QWERTY. <a href="#getting-around">Getting around</a> has the Dvorak ones too.</sub>

<table>
<tr>
<td width="58%"><img src="assets/readme/desktop-terminals.jpg" alt="The desktop with fastfetch, btop and cava tiled over the wallpaper"></td>
<td>

### Pick a wallpaper, everything follows

The shell, window borders, cursor, folder icons, terminal, Steam, Discord, VS Code and
the login screen all take its colours. Video wallpapers work too.

<sub>Settings → Appearance, or <code>/wallpaper</code> in app search</sub>

</td>
</tr>
<tr>
<td>

### Glass, lit by the accent

Toggles, sound, notifications and system stats are one key away, and you can reply to messages from
apps that allow it. Not into glass? Turn it off and the same design goes solid.

<sub><code>Super+S</code> opens the sidebar</sub>

</td>
<td width="58%"><img src="assets/readme/sidebar-panel.jpg" alt="The sidebar: system stats, quick toggles, volume and mic, and notifications"></td>
</tr>
<tr>
<td width="58%"><img src="assets/readme/launcher-grid-2.jpg" alt="The game launcher's library: a row of cover art under a toolbar"></td>
<td>

### All your games in one place

Steam, Lutris and anything you add, with cover art, news, achievements, captures, ProtonDB, launch options
and Steam's download queue.

<sub><code>Super+Shift+S</code> opens the launcher</sub>

</td>
</tr>
<tr>
<td>

### Never leave the game

An overlay with CPU and GPU dials, each app's volume and the notifications you missed. Save the last
minute as a clip, take a screenshot, or put up your own crosshair.

<sub><code>Super+Shift+U</code> opens the overlay</sub>

</td>
<td width="58%"><img src="assets/readme/overlay.jpg" alt="The in-game overlay over a game's menu: quick actions, CPU and GPU dials, volumes, captures and notifications"></td>
</tr>
<tr>
<td width="58%"><img src="assets/readme/settings.jpg" alt="The Settings window on its Appearance page with the wallpaper carousel"></td>
<td>

### No config files to edit

Every option is in one searchable window, with nothing to save or reload. Shortcuts, window rules and
screens included.

<sub><code>Super+G</code> opens Settings</sub>

</td>
</tr>
<tr>
<td>

### One folder, many machines

The same setup on a desktop and a laptop. Screens arrange themselves, hardware you don't have stays
hidden, and each machine keeps its own settings.

<sub>Settings → Display</sub>

</td>
<td width="58%"><img src="assets/readme/control-centre.jpg" alt="The control centre on its Sound page, with Wi-Fi, Bluetooth, Display and Power down the side"></td>
</tr>
</table>

<details>
<summary><b>More screenshots</b></summary>

<br>

<div align="center">

<table>
<tr>
<td width="50%" align="center">
<img src="assets/readme/launcher-2.jpg" alt="A game's page in the launcher, its art behind Play, News, Captures, Achievements and ProtonDB"><br>
<sub><b>Game page</b> · news, captures, achievements, ProtonDB</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/overview.jpg" alt="App search dropping from the bar, the chosen app showing its actions"><br>
<sub><b>App search</b> · apps, clipboard, emoji, passwords, maths, web</sub>
</td>
</tr>
<tr>
<td align="center">
<img src="assets/readme/stats.jpg" alt="Launcher stats: hours played, recently and most played, storage and captures"><br>
<sub><b>Stats</b> · hours, recent and most played, storage</sub>
</td>
<td align="center">
<img src="assets/readme/news.jpg" alt="A game's news: the list of posts and the chosen one open beside it"><br>
<sub><b>News</b> · announcements and patch notes</sub>
</td>
</tr>
<tr>
<td align="center">
<img src="assets/readme/launch-options.jpg" alt="Launch options for a game: GameMode, MangoHud, gamescope, Proton's switches and the launch line"><br>
<sub><b>Launch options</b> · GameMode, MangoHud, gamescope, Proton</sub>
</td>
<td align="center">
<img src="assets/readme/crosshair-2.jpg" alt="Settings on the Crosshair page: a big preview, styles, colours and the parts"><br>
<sub><b>Crosshair</b> · start from a style, tune each part</sub>
</td>
</tr>
<tr>
<td align="center">
<img src="assets/readme/power-menu-2.jpg" alt="The power menu dropping from the bar: lock, sleep, reboot and shut down with their keys"><br>
<sub><b>Power menu</b> · a countdown before anything closes your apps</sub>
</td>
<td align="center">
<img src="assets/readme/cursor-accent.jpg" alt="The cursor in four accents: lavender, teal, coral and grey" width="70%"><br>
<sub><b>Cursor</b> · takes the wallpaper's accent, like the folder icons</sub>
</td>
</tr>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/calendar.jpg" alt="The calendar window: the month with each event as a coloured bar, and the chosen day and the weeks ahead beside it"><br>
<sub><b>Calendar</b> · your CalDAV calendars, each in its own colour, with reminders</sub>
</td>
</tr>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/polkit.jpg" alt="The password prompt dropping from the bar, saying what is asking and why" width="100%"><br>
<sub><b>Password prompt</b> · says what's asking and why</sub>
</td>
</tr>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/area-picker.jpg" alt="The screenshot area picker over the dimmed screen, its toolbar at the bottom" width="100%"><br>
<sub><b>Area picker</b> · screenshot it, draw on it, search it or copy its text</sub>
</td>
</tr>
</table>

</div>

</details>

<br>

## Install

Made for **Fedora**. The installer brings Hyprland, Quickshell and the rest, and shows a checklist first so you
choose what it sets up.

> [!IMPORTANT]
> On an NVIDIA card, install [its driver](https://rpmfusion.org/Howto/NVIDIA) first. AMD and Intel need nothing.

**1.** Clone it and run the installer.

```sh
git clone https://github.com/Doctoena/Ninomae-Shell.git ~/Ninomae-Shell
~/Ninomae-Shell/install.sh
```

**2.** Reboot and pick the **Hyprland** session on the login screen.

**3.** A welcome window walks you through the look, screens, input, layout, weather, gaming and shortcuts.

**What it changes.** It adds the [Terra](https://terra.fyralabs.com) and
[lionheartp/Hyprland](https://copr.fedorainfracloud.org/coprs/lionheartp/Hyprland/) repositories, and links its
configs into `~/.config`. Anything in the way is moved to `~/.dotfiles-backup-<date>` first. To see it all
without changing anything, run `./install.sh --dry-run`.

### Afterwards

| Command | What it does |
|---|---|
| `ninomae update` | Pulls new files, packages and plugins, says what's new and restarts the shell. Your settings stay as they are. Settings → About does the same without a terminal |
| `ninomae check` | Checks the whole setup and tells you what to fix. Changes nothing |
| `ninomae news` | Everything the last update brought |
| `ninomae setup` | Opens the welcome window again |
| `./install.sh --uninstall` | Removes the config links and restores your backups. Packages and the login screen theme stay |

<details>
<summary><b>Installer options, codecs, Steam and Zen</b></summary>

<br>

| Option | What it does |
|---|---|
| `--update` / `--check` | Same as `ninomae update` / `check`, for when fish isn't set up |
| `--dry-run` | Shows what would happen without changing anything |
| `-y` | Uses the defaults without asking |
| `--redo` | Redoes steps that are already done |
| `--only a,b` / `--skip a,b` | `packages` `codecs` `configs` `shell` `apps` `steam` `music` `sddm` `boot` `fish` |
| `--boot` | Also installs the boot splash |
| `--music` | Also installs [Pear Desktop](https://github.com/pear-devs/pear-desktop) (YouTube Music), themed |
| `--keyboard LAYOUT` | `us`, `de`, `fr`, `us:dvorak`, `de:nodeadkeys`… |

**Codecs** are on by default. They enable [RPM Fusion](https://rpmfusion.org) for full ffmpeg and video
drivers, which clips need on AMD. **Steam** gets themed once you've signed in: a notification offers it, or run
`themes/steam/install-theme.sh`. **Zen** themes itself, and Tuta Mail and your Immich server in it.

</details>

<br>

## Getting around

Shortcuts stay on the same *physical* keys whatever your layout, so the letters depend on it. Here they are for
QWERTY and Dvorak. `Super+[` (Dvorak `Super+/`) lists them all in your own layout's letters, and you can
change any of them there.

| | QWERTY | Dvorak | What's in it |
|---|---|---|---|
| **App search** | `Super+D` | `Super+E` | Apps, settings, clipboard, emoji, your Bitwarden logins, maths, the web |
| **Sidebar** | `Super+S` | `Super+O` | Toggles, sound, notifications and stats. Click CPU or RAM to end the busiest apps |
| **Game launcher** | `Super+Shift+S` | `Super+Shift+O` | Steam, Lutris and added games |
| **In-game overlay** | `Super+Shift+U` | `Super+Shift+G` | Clips, screenshots, crosshair, performance and sound |
| **Control centre** | `Ctrl+Super+.` | `Ctrl+Super+V` | Sound, network, Bluetooth, display and power |
| **Screenshot** | `Super+Shift+A` | `Super+Shift+A` | Area, window or screen. Copy, save, mark it up, search it, copy its text |
| **Record the screen** | `Super+Shift+O` | `Super+Shift+R` | Area, window or screen, with or without sound. Again to stop. Edit it from the notification: cut parts out, crop, speed, sound |
| **Settings** | `Super+G` | `Super+I` | Every option, your own shortcuts and window rules |
| **Lock** | `Super+P` | `Super+L` | Also locks after 5 minutes idle |
| **Power menu** | `Ctrl+Alt+Delete` | `Ctrl+Alt+Delete` | Reboot and shut down wait 5 s so apps can save |

**On the bar**, click anything for more: the player for its controls, the battery for its graph, the clock for
the weather and what's coming up. The **calendar** opens from app search and shows your CalDAV calendars
(Nextcloud, Radicale, iCloud) once you add a server in **Settings → Calendar & weather**. Your **Bitwarden**
logins (bitwarden.com or your own Vaultwarden) show in app search once you log in from **Settings → Search**:
choosing one copies its password, cleared from the clipboard after 30 s. Unlocking asks in the shell's own password prompt. Not using Bitwarden? Turn it off there. While an app **shares your screen**, a red
capsule on the bar says which, with Stop sharing in its drop-down.

<details>
<summary><b>Everyday keys</b></summary>

<br>

| Apps | QWERTY | Dvorak |
|---|---|---|
| Terminal | `Super+Return` | `Super+Return` |
| File manager | `Super+R` | `Super+P` |
| Code editor | `Super+I` | `Super+C` |
| Clipboard history | `Super+.` | `Super+V` |
| Emoji picker | `Super+E` | `Super+.` |
| Task manager | `Ctrl+Shift+Escape` | `Ctrl+Shift+Escape` |

| Windows and workspaces | QWERTY | Dvorak |
|---|---|---|
| Close window | `Super+X` | `Super+Q` |
| Fullscreen | `Super+Y` | `Super+F` |
| Maximise | `Super+H` | `Super+D` |
| Float or tile | `Super+Shift+Space` | `Super+Shift+Space` |
| Move or resize | `Super` + drag, left or right button | the same |
| Go to workspace | `Super+1` … `0` | the same |
| Move window there | `Super+Shift+1` … `0` | the same |
| Scratchpad | `Super+;` | `Super+S` |
| Send window to scratchpad | `Super+Alt+;` | `Super+Alt+S` |

| Desktop | QWERTY | Dvorak |
|---|---|---|
| Show or hide the bar | `Super+C` | `Super+J` |
| Search the screen with Google Lens | `Super+Shift+;` | `Super+Shift+S` |
| Colour picker | `Super+Shift+I` | `Super+Shift+C` |
| Zoom out | `Super+'` | `Super+-` |
| Zoom in | `Super+]` | `Super+=` |
| Mute sound | `Super+Shift+M` | `Super+Shift+M` |
| Mute mic | `Super+Alt+M` | `Super+Alt+M` |
| Sleep | `Super+Shift+P` | `Super+Shift+L` |
| Restart the shell | `Ctrl+Super+O` | `Ctrl+Super+R` |

</details>

<details>
<summary><b>Search prefixes</b></summary>

<br>

Start a search with one of these to look in just one place:

| Prefix | Searches | | Prefix | Searches |
|:---:|---|---|:---:|---|
| `>` | Apps | | `=` | Calculator |
| `;` | Clipboard | | `$` | Shell command |
| `:` | Emoji | | `?` | The web |
| `/` | Actions, like `/wallpaper` | | `*` | Your Bitwarden logins |

</details>

<br>

## Gaming

<table>
<tr><th width="50%">In the launcher</th><th width="50%">While you play</th></tr>
<tr valign="top"><td>

- **Library.** Steam, Lutris, Flatpaks and any app. Hover a cover for hours played. Updated games are marked.
- **Game pages.** News, achievements, captures and ProtonDB. **Stats** shows your hours and what's using the disk.
- **Launch options.** GameMode, MangoHud, gamescope and Proton, kept in step with Steam. On an ultrawide,
  gamescope can run a game at 21:9 or 16:9 in the middle.
- **Customize.** Background, cover, logo and particles from SteamGridDB or a file.
- **Downloads.** Pause, resume and reorder Steam's queue.

</td><td>

- **Overlay** · `Super+Shift+U`. Dials, FPS, each app's volume, captures and notifications.
- **Clip** · `` ` ``. The last minute with sound, and your mic if you turn it on. Only records in games.
- **Screenshot** · `F12`. Works in any game, from Steam or not.
- **Crosshair** · `Super+U`. Design it in Settings, turn it on per game.
- **Game mode** · in the sidebar. Turns off animations, blur and gaps.

</td></tr>
</table>

<sub>Keys for QWERTY. On Dvorak the overlay is <code>Super+Shift+G</code> and the crosshair <code>Super+G</code>.</sub>

Clips land in `~/Videos/Clips/<game>/` and screenshots in `~/Pictures/Screenshots/Games/<game>/`. Both show
on the game's page, where `T` trims a clip and `Ctrl+C` copies it for Discord. **Settings → Games** installs
GE-Proton and removes versions no game uses.

<details>
<summary><b>Steam, Immich and API keys</b></summary>

<br>

- **Steam** is themed with [Millennium](https://github.com/SteamClientHomebrew/Millennium) and
  [Material-Theme](https://github.com/kuska1/Material-Theme). A small Ninomae plugin lets the launcher
  control downloads and launch options without restarting Steam. If a Steam update breaks it, the launcher
  opens Steam's own pages instead.
- **Immich.** Set an [Immich](https://immich.app) server in **Settings → Captures** and the cloud button
  backs captures up to an album per game.
- **API keys** for Steam and SteamGridDB are optional and fetch better art. They're kept in your keyring.

</details>

<br>

## Colours

[matugen](https://github.com/InioX/matugen) makes the colours from your wallpaper, and the rest of the
desktop follows.

| When | What updates |
|---|---|
| **Straight away** | Shell, borders, cursor, folder icons, kitty, Steam, Discord (Vesktop), VS Code, login screen |
| **Next time they open** | GTK and Qt apps, Zen (with Tuta Mail and Immich), YouTube Music |
| **After** `sudo themes/boot/install-boot-theme.sh` | The boot splash |

> [!TIP]
> For an ultrawide, put a copy named with its size beside the wallpaper (`purpgirl_5120x1440.png` next
> to `purpgirl.png`). Each screen uses the closest shape, and the pickers show the pair as one wallpaper.
> The bar keeps to the screen's 21:9 middle there, which **Settings → Bar** can change.

<br>

## Help

| Problem | Fix |
|---|---|
| Not sure what's wrong | `ninomae check` |
| The shell is stuck or looks wrong | `Ctrl+Super+O` restarts it (Dvorak `Ctrl+Super+R`) |
| Something isn't working | `qs log -c Ninomae` shows the log |
| A setup step failed | `ninomae update`, or run `./install.sh` again |
| Colours didn't update | **Settings → Appearance → Apply theming changes** |

Still stuck? [Open an issue](https://github.com/Doctoena/Ninomae-Shell/issues) with what `ninomae check` says.

<details>
<summary><b>Where things are</b></summary>

<br>

```text
~/Ninomae-Shell
├── install.sh, setup/          the installer and its checks
├── config/                     app configs, linked into ~/.config
│   ├── hypr/                   Hyprland
│   ├── matugen/                colour templates
│   ├── ninomae-shell/          config.default.json → config.json (yours, not in git)
│   └── quickshell/
│       ├── Ninomae/            the shell: modules/ on screen, services/ behind it
│       └── plugins/            ninomae-blobs: gooey drawers and launcher particles
├── themes/                     login, boot splash, Steam, Zen, Discord, VS Code, YouTube Music
└── assets/                     fonts, icons, cursors, wallpapers
```

Every option and its default is in `modules/common/Config.qml`, sizes and colours in `Appearance.qml`.
The blob plugin rebuilds itself after Qt updates. Until it has, the drawers open without the gooey effect.

</details>

<br>

<div align="center">

<sub>Built on <a href="https://github.com/end-4/dots-hyprland">illogical-impulse</a> by end-4, with ideas from <a href="https://github.com/caelestia-dots/shell">Caelestia</a>.<br>
Licensed under the <a href="LICENSE">GNU GPL v3</a>. Wallpapers belong to their artists.</sub>

</div>
