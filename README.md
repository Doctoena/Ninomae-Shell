<div align="center">

<img src="assets/readme/banner-2.webp" alt="Ninomae: a Fedora + Hyprland desktop that colours itself from your wallpaper" width="100%">

A custom glass [Quickshell](https://quickshell.org) shell, a game launcher that can stand in for Steam's library,
and one script that sets it all up. Change the wallpaper and everything follows.

![Fedora 44](https://img.shields.io/badge/Fedora-44-8b5cf6?style=flat-square&logo=fedora&logoColor=white)
![Hyprland 0.57](https://img.shields.io/badge/Hyprland-0.57-8b5cf6?style=flat-square&logo=hyprland&logoColor=white)
![Quickshell 0.3](https://img.shields.io/badge/Quickshell-0.3-8b5cf6?style=flat-square&logo=qt&logoColor=white)
![kitty + fish](https://img.shields.io/badge/kitty-fish-8b5cf6?style=flat-square&logo=gnometerminal&logoColor=white)
![Licence GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-8b5cf6?style=flat-square)

[Screenshots](#screenshots) · [Install](#install) · [Using it](#using-it) · [Keybinds](#keybinds) · [Colours](#wallpaper-and-colours) · [Gaming](#gaming) · [Help](#troubleshooting)

</div>

<br>

## Highlights

|  |  |
|---|---|
| 🎨 **Wallpaper theming** | One wallpaper recolours the shell, window borders, cursor, folder icons, terminal, Steam, Discord, VS Code and the login screen. Video wallpapers work too. |
| 🪟 **Glass shell** | Bar, sidebar, drawers and windows in frosted glass, lit by the accent. Turn the glass off and the same design goes solid. |
| 🎮 **Game launcher** | Steam, Lutris and any app you add, with cover art, news, achievements, captures, stats and launch options. |
| 🕹️ **Made for playing** | An overlay, clips of the last minute, screenshots and your own crosshair, in any game. |
| ⚙️ **Live settings** | Every option in one searchable window, applied the moment you change it. |
| 💻 **One folder, many machines** | The same setup on a desktop and a laptop. Hardware you don't have is hidden. |

<br>

## Screenshots

<div align="center">

<table>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/desktop-terminals.jpg" alt="The desktop with fastfetch, btop and cava tiled over the wallpaper" width="100%"><br>
<sub><b>Desktop</b> · the terminal, borders and bar all take their colours from the wallpaper</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/launcher-grid-2.jpg" alt="The game launcher's library: a row of cover art under a toolbar"><br>
<sub><b>Game launcher</b> · Steam, Lutris and games you add</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/launcher-2.jpg" alt="A game's page in the launcher, its art behind Play, News, Captures, Achievements and ProtonDB"><br>
<sub><b>Game page</b> · news, captures, achievements and ProtonDB</sub>
</td>
</tr>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/overlay.jpg" alt="The in-game overlay over a game's menu: the game's panel with quick actions, CPU and GPU dials over a graph, and volumes, and the session's captures and notifications on the right"><br>
<sub><b>In-game overlay</b> · clips, screenshots, performance and sound without leaving the game</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/overview.jpg" alt="App search dropping from the bar, the chosen app showing its actions"><br>
<sub><b>App search</b> · apps, settings, clipboard, emoji, maths, web</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/sidebar-panel.jpg" alt="The sidebar: a greeting with the weather, system stats, quick toggles, volume and mic, and notifications"><br>
<sub><b>Sidebar</b> · system stats, toggles, volume and mic, notifications</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/settings.jpg" alt="The Settings window on its Appearance page with the wallpaper carousel"><br>
<sub><b>Settings</b> · every option, applied live</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/power-menu-2.jpg" alt="The power menu dropping from the bar: lock, sleep, reboot and shut down with their keys"><br>
<sub><b>Power menu</b> · a countdown before anything closes your apps</sub>
</td>
</tr>
</table>

</div>

<details>
<summary><b>More screenshots</b></summary>

<br>

<div align="center">

<table>
<tr>
<td colspan="2" align="center">
<img src="assets/readme/stats.jpg" alt="Launcher stats: hours played, recently and most played, storage and captures"><br>
<sub><b>Stats</b> · your hours, what you've played lately and most, what's taking the space</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/launch-options.jpg" alt="Launch options for a game: GameMode, MangoHud, gamescope, Proton's switches and the launch line"><br>
<sub><b>Launch options</b> · GameMode, MangoHud, gamescope and Proton</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/news.jpg" alt="A game's news: the list of posts and the chosen one open beside it"><br>
<sub><b>News</b> · announcements and patch notes, new posts marked</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/crosshair-2.jpg" alt="Settings on the Crosshair page: a big preview, styles to start from, colours and the parts"><br>
<sub><b>Crosshair</b> · start from a style, tune each part</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/control-centre.jpg" alt="The control centre on its Sound page, with Wi-Fi, Bluetooth, Display and Power down the side"><br>
<sub><b>Control centre</b> · sound (each app on its own output, mic noise suppression and a gate, sound presets and an EQ graph to shape them by hand), Wi-Fi, Bluetooth, display and power</sub>
</td>
</tr>
<tr>
<td width="50%" align="center">
<img src="assets/readme/polkit.jpg" alt="The password prompt dropping from the bar, saying what is asking and why"><br>
<sub><b>Password prompt</b> · says what's asking and why</sub>
</td>
<td width="50%" align="center">
<img src="assets/readme/area-picker.jpg" alt="The screenshot area picker over the dimmed screen, its toolbar at the bottom"><br>
<sub><b>Area picker</b> · screenshot it, draw on it, search it or copy its text</sub>
</td>
</tr>
</table>

<img src="assets/readme/cursor-accent.jpg" alt="The cursor in four accents: lavender, teal, coral and grey" width="300">

<sub><b>Cursor</b> · takes the wallpaper's accent, like the folder icons</sub>

</div>

</details>

<br>

## Install

You need **Fedora** (made on 44). The installer adds Hyprland, Quickshell and the rest.

```sh
git clone https://github.com/Doctoena/Ninomae-Shell.git ~/Ninomae-Shell
cd ~/Ninomae-Shell
./install.sh
```

The installer shows a checklist of what to set up and asks for your keyboard layout, offering the one
this computer uses now. Then reboot and pick the **Hyprland** session on the login screen. A welcome
window walks you through the look, screens and input, the window layout, time and weather, gaming and
the shortcuts, showing each choice as you make it.

> [!NOTE]
> - Anything it replaces is backed up to `~/.dotfiles-backup-<date>`.
> - The folder has to live at `~/Ninomae-Shell`. Cloned somewhere else? The installer moves it.
> - It's safe to run again. It only changes what isn't set up yet.

### Updating and removing

```sh
ninomae update             # new files, packages and plugins, then a shell restart
ninomae check              # is everything in place? (changes nothing)
ninomae setup              # the welcome window again
./install.sh --uninstall   # take the links out and put your backups back
```

Not using fish? `./install.sh --update` and `./install.sh --check` do the same. Updates never touch your
settings: `config.json` isn't in git, and your weather city is kept outside the folder.

<details>
<summary><b>Codecs, Steam and Zen</b></summary>

<br>

**Multimedia codecs** are on by default. They turn on [RPM Fusion](https://rpmfusion.org) for the full
ffmpeg and video drivers, which gameplay clips need on AMD graphics. Skip them with `--skip codecs`.

**Steam and Zen** are themed once they've been opened for the first time. Zen themes itself. For Steam,
open it once, sign in and close it, and a notification offers to theme it. Turned it down? Run
`themes/steam/install-theme.sh` any time.

</details>

<details>
<summary><b>Installer options</b></summary>

<br>

| Option | What it does |
|---|---|
| `--update` / `--check` | The same as `ninomae update` / `ninomae check` |
| `--uninstall` | Remove the links and restore your backups (packages and this folder stay) |
| `--dry-run` | Show what would happen without changing anything |
| `-y` | Don't ask, use the defaults |
| `--redo` | Set up again what already is (a re-run skips it) |
| `--only a,b` / `--skip a,b` | Pick components: `packages` `codecs` `configs` `shell` `apps` `steam` `music` `sddm` `boot` `fish` |
| `--boot` | Also install the boot splash (off by default) |
| `--music` | Also install YouTube Music, the [Pear Desktop](https://github.com/pear-devs/pear-desktop) app themed with your wallpaper (off by default) |
| `--keyboard LAYOUT` | Set the layout without asking: `us`, `de`, `fr`, `us:dvorak`, `de:nodeadkeys`… |

</details>

<br>

## Using it

| | Open with | What's in it |
|---|---|---|
| **Bar** | Always there | Workspaces, what's playing, the tray, battery, status and clock. Each opens its own drawer |
| **Sidebar** | `Super+O` | Quick toggles, sound, notifications and system stats. Click CPU or RAM for the apps using the most, and end one |
| **App search** | `Super+E` | Launch apps and search |
| **Game launcher** | `Super+Shift+O` | Your Steam, Lutris and added games |
| **In-game overlay** | `Super+Shift+G` | While a game runs: clips, screenshots, the crosshair, performance and sound |
| **Screenshot** | `Super+Shift+A` | A region, window or the whole screen. Save and copy it, draw on it, search the web for it or copy its text |
| **Settings** | `Super+I` | Every option, applied live, plus your own shortcuts and window rules |
| **Keybinds** | `Super+/` | Every shortcut, searchable. Change them, turn them off or add your own |
| **Lock** | `Super+L` | Also locks by itself after 5 minutes (Settings → Lock & power changes when) |
| **Power menu** | `Ctrl+Alt+Delete` | Reboot and shut down count down for 5 seconds, and apps are asked to close so they can save |

<details>
<summary><b>Search prefixes</b></summary>

<br>

Start a search with a symbol to search one thing:

| Prefix | Searches | | Prefix | Searches |
|:---:|---|---|:---:|---|
| `>` | Apps | | `=` | Calculator |
| `;` | Clipboard (last 300 copies, newest 40 images) | | `$` | Run a shell command |
| `:` | Emoji | | `?` | The web |
| `/` | Actions, like `/wallpaper` | | | |

</details>

<br>

## Keybinds

The ones you'll use most. `Super+/` has the rest, and **Edit** there changes them.

<table>
<tr><th>Apps and windows</th><th>Workspaces and desktop</th></tr>
<tr valign="top"><td>

| Keys | Action |
|---|---|
| `Super+Return` | Terminal |
| `Super+P` | File manager |
| `Super+C` | Code editor |
| `Super+V` | Clipboard history |
| `Super+.` | Emoji picker |
| `Super+Q` | Close window |
| `Super+F` | Fullscreen |
| `Super+D` | Maximise |
| `Super+Shift+Space` | Float or tile |

</td><td>

| Keys | Action |
|---|---|
| `Super+1` … `0` | Go to workspace |
| `Super+Shift+1` … `0` | Move window there |
| `Super+S` | Scratchpad |
| `Super+J` | Show or hide the bar |
| `Super+Shift+C` | Colour picker |
| `Super+-` / `Super+=` | Zoom out / in |
| `` ` `` / `F12` | Save a clip / screenshot in a game |
| `Super+G` | Show or hide the crosshair |
| `Super+Shift+L` | Sleep |
| `Super+Ctrl+R` | Restart the shell |

</td></tr>
</table>

> [!TIP]
> The letters are for **US Dvorak**. On any other layout each shortcut stays on the same *physical* key,
> so lock (`Super+L`) becomes `Super+P` on QWERTY. Settings always shows the keys as your layout prints
> them. Change the layout in **Settings → Input**.

<br>

## Wallpaper and colours

Change the wallpaper in **Settings → Appearance**, or type `/wallpaper` in app search. The whole desktop
recolours to match, with colours made by [matugen](https://github.com/InioX/matugen).

| When | What updates |
|---|---|
| **Straight away** | The shell, window borders, cursor, folder icons, kitty, Steam, Discord (Vesktop), VS Code, the login screen |
| **Next time you open them** | GTK and Qt apps, Zen, YouTube Music |
| **After** `sudo themes/boot/install-boot-theme.sh` | The boot splash |

**Ultrawide and other shapes.** Put a version made for another screen shape next to the wallpaper, named
with its size, like `purpgirl_5120x1440.png` beside `purpgirl.png`. Each screen shows the version closest
to its shape, and the pickers show the pair as one wallpaper.

<br>

## Gaming

### The launcher

`Super+Shift+O`

- **Library.** Steam, Lutris and any app you add, Flatpaks too. Hover a cover for your hours and a ▶ that
  starts it. A game that updated since you last played says so.
- **Game pages.** News, achievements, captures and ProtonDB. **Stats** on the toolbar has your hours and
  what's taking the space.
- **Launch options.** GameMode, MangoHud, gamescope and Proton's switches, kept in step with Steam's own.
- **Customize.** Change a game's background, cover, logo and particles, from SteamGridDB or a file,
  previewed as you hover.
- **Downloads.** Pause and resume Steam's downloads, move one to the top, and see what Steam is doing
  while a game starts.
- **Proton.** **Settings → Games** installs the latest GE-Proton and removes versions no game uses.

### While you play

| | Key | |
|---|:---:|---|
| **Overlay** | `Super+Shift+G` | Quick actions, CPU and GPU dials, FPS with MangoHud, each app's volume, this session's captures and what came in while you played |
| **Clip** | `` ` `` | Saves the last minute with game audio, voice chat and your mic. Nothing records outside games |
| **Screenshot** | `F12` | In any game, Steam's too |
| **Crosshair** | `Super+G` | Design it in **Settings → Crosshair**, turn it on per game under Play |
| **Game mode** | Sidebar | Turns off animations, blur and gaps |

Clips go to `~/Videos/Clips/<game>/` and screenshots to `~/Pictures/Screenshots/Games/<game>/`. Both show
on the game's page, where `T` trims a clip and `Ctrl+C` copies it, ready to paste into Discord. Change the
clip key and length in **Settings → In game**.

<details>
<summary><b>Steam, Immich and API keys</b></summary>

<br>

- **Steam** is themed with [Millennium](https://github.com/SteamClientHomebrew/Millennium) and
  [Material-Theme](https://github.com/kuska1/Material-Theme). A small Ninomae plugin lets the launcher
  control downloads and save launch options without restarting Steam. When a Steam update breaks them
  for a day or two, the launcher opens Steam's own pages instead.
- **Immich.** Set an [Immich](https://immich.app) server in **Settings → In game**, and the cloud button
  backs captures up to an album named after the game.
- **API keys** for Steam and SteamGridDB are optional and get better art. Add them in
  **Settings → Games**. They're kept in your keyring, not in this folder.

</details>

<br>

## More than one computer

The same folder works on a desktop and a laptop.

- **Screens set themselves up** at their best resolution and refresh rate. **Settings → Display**
  arranges them, turns one off or mirrors another, and remembers each monitor's settings wherever you
  plug it in.
- **Hardware you don't have is hidden.** Battery options only show on a laptop, touchpad options only
  with a touchpad.
- **Each machine keeps its own settings**, since `config.json` isn't in git.

<br>

## Under the hood

<details>
<summary><b>Where things are</b></summary>

<br>

```text
~/Ninomae-Shell
├── install.sh, setup/          the installer, and the checks (setup/check.sh)
├── config/                     app configs, linked into ~/.config
│   ├── hypr/                   Hyprland
│   ├── matugen/                colour templates
│   ├── ninomae-shell/          config.default.json, copied to config.json (your settings, not in git)
│   └── quickshell/
│       ├── Ninomae/            the shell
│       └── plugins/            ninomae-blobs: the gooey drawers and the launcher's particles
├── themes/                     login screen, boot splash, Steam, Zen, Discord, VS Code, YouTube Music
└── assets/                     fonts, icons, cursors, wallpapers
```

In `config/quickshell/Ninomae/`:

| Path | What's there |
|---|---|
| `modules/` | Everything on screen: bar, sidebar, app search, lock screen, game launcher, settings pages… |
| `modules/common/Config.qml` | Every option and its default |
| `modules/common/Appearance.qml` | Sizes, fonts and colours |
| `services/` | Audio, network, notifications, weather, games… |
| `scripts/colors/switchwall.sh` | Applies a new wallpaper and its colours |

The blob plugin is compiled, and rebuilds itself after Qt updates. Until it has, the drawers are plain.

</details>

<br>

## Troubleshooting

| Problem | Fix |
|---|---|
| Not sure what's wrong | `ninomae check` looks over the whole setup and says what to fix |
| The shell is stuck or looks wrong | `Super+Ctrl+R` restarts it |
| Something isn't working | `qs log -c Ninomae` shows the shell's log |
| A setup step failed | `ninomae update`, or run `./install.sh` again |
| Colours didn't update | **Settings → Appearance → Apply theming changes** |

Still stuck? [Open an issue](https://github.com/Doctoena/Ninomae-Shell/issues) with what `ninomae check` says.

<br>

<div align="center">

Built on [illogical-impulse](https://github.com/end-4/dots-hyprland) by end-4, with ideas from
[Caelestia](https://github.com/caelestia-dots/shell).

Licensed under the [GNU GPL v3](LICENSE). Wallpapers belong to their artists.

</div>
