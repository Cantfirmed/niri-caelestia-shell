# Tasks

## Doing

## Todo

## Done

- [x] Add and verify a persistent option to hide future event dates under the clock while retaining today's time.

- [x] Implement private ICS subscriptions, file watching, offline cache and recurring events.
- [x] Add Nexus calendar management and provider help.
- [x] Integrate both calendars, agenda, reminders and clock indicator.
- [x] Verify calendar behavior and isolated multi-scale UI.

- [x] Make the Ubuntu/Kubuntu installer prominent in the README and verify the guidance.

- [x] Install the shell’s required fonts on Ubuntu without replacing user configuration.
- [x] Resolve missing application icons in the Ubuntu installer’s launch environment.
- [x] Verify fonts and launcher rendering in the Kubuntu VM and update the installation guide.

- [x] Verify the installed shell and launcher in a GPU-accelerated Kubuntu 26.10 Niri VM; missing icons and fonts remain visible in the default installation.

- [x] Verify Kubuntu 26.10 plugin build and shell IPC under headless Weston.

- [x] Build the Niri & Caelestia interactive tutorial (live keymap/keybindings parser, transparent keyboard overlay, shell IPC/keybinding, hotkey cheatsheet launcher, isolated multi-scale verification).

- [x] Run the Ubuntu installer in Kubuntu and fix confirmed build failures.

- [x] Rebuild C++ plugin, run `./scripts/verify-deltas.sh`, and visually/functionally test plugins in the isolated Niri/Xvfb sandbox.
- [x] Create the `.agents/skills/caelestia-plugin/` Agent Skill (SKILL.md, references, and example plugin) and update docs/delta checks.
- [x] Archive and migrate manga and novel readers to `~/.config/caelestia/plugins/`, and remove them from the main repository.
- [x] Build drop-in plugin loader (`~/.config/caelestia/plugins/`), IPC, drawer slots, and dynamic Nexus `PluginsPage` / `AboutPage` support.

- [x] Prepare an isolated Kubuntu 26.10 virtual machine for installer testing.

- [x] Optimize hotkeys cheatsheet performance (virtualized `ListView`, lightweight `KeyBadge`, precomputed search index) and automatic type-to-search focus in `modules/hotkeys/{Wrapper,Content,KeyBadge}.qml`, verified in isolated Niri/Xvfb sandbox.

- [x] Fix broken collapsed layout, scrollbar, keyboard focus, and scaling in the hotkeys cheatsheet (`modules/hotkeys/{Wrapper,Content,KeyBadge}.qml`) and verify across `0.8x`–`1.5x` and `native` in the isolated Niri/Xvfb sandbox.

- [x] Hide screenshot tool (`AreaPicker` / `Picker.qml`) floating UI immediately on click-and-drag and prevent dragging/releasing over the toolbar area from blocking or canceling capture.
- [x] Verify screenshot tool idle, drag-over-toolbar, release-over-toolbar, and multi-scale rendering in the isolated Niri/Xvfb sandbox.

- [x] Fix Bluetooth connection & audio profile reliability in `services/BluetoothAudio.qml` (tracked `bluetoothctl` connect/disconnect, adapter/pair/block checks, automatic A2DP profile & sink activation, live device state refresh, error reporting).
- [x] Redesign and fix layout/overlapping issues in `modules/bar/popouts/Bluetooth.qml` and `modules/bar/popouts/BluetoothCodec.qml` (proper `implicitWidth`, scrollable lists, full device names, no text/icon overlap, multi-headset & output switching, screen-height clamping in `ClipWrapper.qml`).
- [x] Wire `BluetoothStatus.qml`, `Content.qml`, `BluetoothPage.qml`, and `BtDeviceInfo.qml` to the improved connection & headset codec flow.
- [x] Visually and functionally test across scales (`0.8x`, `1.0x`, `1.25x`, `1.5x`, `native`) in the isolated Niri/Xvfb sandbox and inspect all captured screenshots.

- [x] Implement a safe one-command Arch installer.
- [x] Implement a one-command Ubuntu installer.
- [x] Document installer behavior and verify both scripts (syntax and isolated mocked checks; clean distribution installs not tested).

- [x] Replace the upstream Hyprland README with Niri-specific Arch and Ubuntu installation guidance.
- [x] Verify the documented dependencies, commands and configuration against this checkout.

- [x] Document and smoke-test the isolated Niri/Quickshell workflow for agents.

- [x] Fix per-output scaling, lockscreen sizing and Nexus settings layout.
- [x] Visually check lockscreen, Displays, Wallpaper & style and Network in nested Niri at 1280×800 and 1920×1080, covering 0.8×, 1×, 1.25×, 1.5× and native scaling.

- [x] Fix Wi-Fi password entry in Nexus (`NetworkPasswordPage`, `NetworkList`, `NetworkConnection`) and bar/sidebar popout (`WirelessPassword`, `Network`, `Wrapper`, `ContentWindow`, `Interactions`)

- [x] Fix Quickshell/Niri logout crash (use `niri msg action quit -s` instead of `logind.Session.Terminate` in `shell.json`, `SessionManager::logout()`, `SessionConfig`, and `LauncherConfig`)

- [x] Resume-from-suspend / output-loss SIGSEGV — fixed in Quickshell via
  [patches/quickshell/0001-defer-window-teardown.patch](patches/quickshell/0001-defer-window-teardown.patch)
  (`ProxyWindowBase::deleteWindow()` now defers window destruction past the item
  tree). Rebuild with `scripts/build-quickshell.sh` after every Qt upgrade.
  See `AGENTS.md` → "SIGSEGV on output loss / resume-from-suspend".
  Second patch (`0002-defer-lock-surface-teardown.patch`) covers the same bug in
  `WlSessionLockSurface` (resume while locked). The temporary resume guard was
  removed 2026-11-01. Optional follow-up:
  [Stable Per-Screen Windows](tasks/stable-per-screen-windows/task.md) to avoid
  the visual rebuild on hotplug.

- [x] [Display Settings Engine & Multi-Monitor Hotplug](tasks/display-settings-engine/task.md)
  See [DESIGN.md](tasks/display-settings-engine/DESIGN.md)
- [x] [Native Niri IPC C++ Transaction & Move Batching](tasks/niri-ipc-batch-transactions/task.md)
  See [DESIGN.md](tasks/niri-ipc-batch-transactions/DESIGN.md)
- [x] [Niri Infinite Ribbon Mini-Map for Taskbar](tasks/niri-ribbon-minimap/task.md)
  See [DESIGN.md](tasks/niri-ribbon-minimap/DESIGN.md)
- [x] [Compositor Abstraction Layer for Upstream Syncs](tasks/compositor-abstraction-layer/task.md)
  See [DESIGN.md](tasks/compositor-abstraction-layer/DESIGN.md)
- [x] [Biri Shaders Live Uniform Studio & M3 Palette Binding](tasks/biri-shader-uniform-studio/task.md)
  See [DESIGN.md](tasks/biri-shader-uniform-studio/DESIGN.md)
- [x] Try to get better Utility Panel mouse over
