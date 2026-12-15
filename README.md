# Niri Caelestia Shell

A [Quickshell](https://quickshell.org/) desktop shell for the [Niri](https://github.com/YaLTeR/niri) Wayland compositor, based on [Caelestia Shell](https://github.com/caelestia-dots/shell). This fork includes a Niri workspace bar, dashboard, launcher, notifications, utilities, lock screen and Nexus settings.

## Installation

This repository contains the shell and an example Niri configuration. It does not configure a complete desktop session or install a display manager. Start from a working Niri Wayland session. The shell requires Qt **6.11 or newer**; Quickshell and the plugin must use the same Qt installation.

### One-command installers

From an existing checkout, run the appropriate installer as your normal user:

```sh
bash scripts/install-arch.sh
# or, on Ubuntu or Kubuntu:
bash scripts/install-ubuntu.sh
```

To install without cloning first, download and run the corresponding script:

```sh
# Arch Linux and Arch-based distributions
bash -c 'f=$(mktemp); trap "rm -f \"$f\"" EXIT; curl -fsSL https://raw.githubusercontent.com/Cantfirmed/niri-caelestia-shell/main/scripts/install-arch.sh -o "$f" && bash "$f"'
```

```sh
# Ubuntu and Kubuntu
bash -c 'f=$(mktemp); trap "rm -f \"$f\"" EXIT; curl -fsSL https://raw.githubusercontent.com/Cantfirmed/niri-caelestia-shell/main/scripts/install-ubuntu.sh -o "$f" && bash "$f"'
```

Review scripts downloaded from the internet before running them. Both installers need network access and `sudo`, clone this fork to `~/.config/quickshell/niri-caelestia-shell` if needed, build the local plugin, and print launch instructions. They reuse an existing checkout without updating it and do not replace your Niri configuration or configure autostart.

**Arch:** the installer uses `paru` or `yay` for official and AUR dependencies; if neither is installed, it builds `paru` from the AUR. Package installation can prompt for review or confirmation. If a `niri` executable is already installed, it does not install a replacement compositor. The upstream `caelestia-shell` packages are not this fork.

**Ubuntu and Kubuntu:** the installer targets Ubuntu 24.04–26.10 on x86-64, with the Universe repository enabled. It downloads Qt 6.11.3 and builds Quickshell, M3Shapes, libcava and, if absent, Niri under `~/.local/share/niri-caelestia`. It also installs shell fonts for the current user and the Breeze icon theme. The printed launch command defaults to Breeze; set `QS_ICON_THEME` to choose another installed theme. Installation may take considerable time and disk space. It does not configure PAM, a display manager or optional tools such as `matugen`; lock-screen authentication may need a PAM policy. The build was tested on a Kubuntu 26.10 VM; other releases have not been verified. This source-build path depends on upstream source and package availability.

To install into a different checkout path, pass it as the first argument to either script.

### Build and launch

For a manual build with dependencies already installed, run from the checkout:

```sh
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

In an existing Niri session, start one shell instance with the local plugin and libraries on its search paths. The Ubuntu installer uses a private Qt and Quickshell; use the complete launch command it prints instead:

```sh
cd ~/.config/quickshell/niri-caelestia-shell
export QML_IMPORT_PATH="$PWD/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export QML2_IMPORT_PATH="$PWD/build/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
export LD_LIBRARY_PATH="$PWD/build/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
qs -p "$PWD/shell.qml"
```

Keep the terminal open while testing. Do not start a second copy if your session already runs the shell. To start it automatically, use these same environment variables and `qs -p` command in your Niri startup configuration, with absolute paths appropriate to your account.

> **Bundled Niri configuration:** [`niri/config.kdl`](niri/config.kdl) and its included files are examples from the author's setup. They contain example services and output settings. Review and adapt the files before using them; do not blindly replace an existing `~/.config/niri`. Back up your existing configuration first. Validate your adapted configuration with `niri validate --config ~/.config/niri/config.kdl`.

[`niri/caelestia.kdl`](niri/caelestia.kdl) contains example shell IPC bindings; merge its bindings into your existing Niri configuration and adapt its startup paths. If using the example `qs -c niri-caelestia-shell` bindings, the checkout must remain at `~/.config/quickshell/niri-caelestia-shell`.

## Usage

Example bindings in the bundled Niri configuration (Mod is normally Super):

| Shortcut | Action |
| --- | --- |
| Mod+Space | Launcher |
| Mod+D | Dashboard |
| Mod+I | Nexus settings |
| Mod+N | Utilities |
| Mod+Shift+N | Notifications |
| Mod+W | Wallpaper selector |
| Mod+L | Lock screen |
| Mod+Ctrl+T | Niri & Caelestia interactive tutorial |

The interactive tutorial reads your active Niri keymap and keybindings and highlights the configured keys on a transparent on-screen keyboard. Open it with `Mod+Ctrl+T`, the **Tutorial** button in the hotkey cheatsheet, or `qs -c niri-caelestia-shell ipc call tutorial toggle`.

List and invoke IPC commands for the named checkout:

```sh
qs -c niri-caelestia-shell ipc show
qs -c niri-caelestia-shell ipc call drawers toggle launcher
```

The dashboard profile picture is `~/.face`. Wallpapers default to `~/Pictures/Wallpapers`; choose one with the wallpaper selector. Wallpaper colour generation requires `matugen` and its configuration.

### Personal calendars

Hover over the bar clock and click **Add a calendar**, or open **Calendars** in Nexus. Choose a local `.ics` file or paste a private `https://` or `webcal://` subscription link, not a calendar's web page. The calendars are read-only. For an existing checkout, run `bash scripts/install-calendar.sh` to install the calendar dependencies (Ubuntu: install `python3-venv` first).

Select a day in the popup or dashboard to see its events. Select an event for details, or the month title to return to today. Nexus lets you hide individual calendars, change their colors, show the next event under the clock, or enable ten-minute reminders for timed events.

To keep today’s next event time under the clock without showing dates for later days, leave **Next event** on and turn off **Show future dates**.

Local files update when changed. Subscriptions refresh every 15 minutes; the last successful copy stays available offline. Treat private links like passwords. Links and cached events are stored under `$XDG_DATA_HOME/niri-caelestia/calendars` (default `~/.local/share/niri-caelestia/calendars`), outside `shell.json`.

## Configuration

Shell settings are read from `~/.config/caelestia/shell.json`; omitted settings use defaults. The repository's [`shell.json`](shell.json) is an example, not automatically installed. Per-monitor overrides can be placed in `~/.config/caelestia/monitors/<output>/shell.json`. List Niri output names with:

```sh
niri msg -j outputs | jq -r 'keys[]'
```

For example, to hide the persistent bar on `DP-1`:

```json
{
  "bar": { "persistent": false }
}
```

Save that example as `~/.config/caelestia/monitors/DP-1/shell.json`. Some settings are global and do not support per-monitor overrides. Internal appearance tokens can also be adjusted in `~/.config/caelestia/shell-tokens.json`.

## Updating

Update the checkout, then rebuild the plugin before restarting the shell:

```sh
cd ~/.config/quickshell/niri-caelestia-shell
git pull --ff-only
cmake --build build
```

If build dependencies or Qt change, reconfigure with the CMake command above. Quickshell uses Qt private APIs; use a Quickshell build matching the installed Qt version. The local [`scripts/build-quickshell.sh`](scripts/build-quickshell.sh) applies this fork's window-teardown patches, but has machine-specific build prerequisites; review it before use.

## Credits

Based on [Caelestia Shell](https://github.com/caelestia-dots/shell), built with [Quickshell](https://quickshell.org/). Thanks to their authors and contributors.
