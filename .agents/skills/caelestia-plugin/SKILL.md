---
name: caelestia-plugin
description: >-
  Author, install, debug, and test drop-in plugins for Niri Caelestia Shell
  under ~/.config/caelestia/plugins/. Use when asked to create a new shell
  plugin, convert an existing feature into a plugin, wire plugin IPC or Niri
  keybindings, or troubleshoot a plugin failing to load in Nexus -> Plugins.
---

# Authoring Niri Caelestia Shell Plugins

Drop-in plugins live outside the main shell repository in `~/.config/caelestia/plugins/<plugin-id>/` (overridable via `CAELESTIA_PLUGINS_DIR`). They require **no C++ recompilation** and can provide a persistent background service (`Service.qml`), a lazy-loaded per-screen drawer or overlay (`Panel.qml`), or both.

## 1. Directory Layout

```text
~/.config/caelestia/plugins/<plugin-id>/
├── manifest.json      # Required: metadata, entrypoints, slot & focus rules
├── Service.qml        # Optional: global Scope/QtObject alive while enabled
├── Panel.qml          # Optional: per-screen Item lazy-loaded while open
├── components/        # Optional: local QML components (import "./components")
└── scripts/           # Optional: helper scripts (resolved via plugin.dir)
```

Use [examples/hello-plugin/](./examples/hello-plugin/) as a minimal working starter template.

## 2. Create `manifest.json`

```json
{
  "id": "my-plugin",
  "name": "My Plugin",
  "version": "1.0.0",
  "description": "Short summary shown in Settings -> Plugins",
  "author": "your-name",
  "category": "Tools",
  "icon": "extension",
  "defaultEnabled": true,
  "service": "Service.qml",
  "panel": {
    "entry": "Panel.qml",
    "position": "center",
    "keyboardFocus": "exclusive",
    "shortcutHint": "Mod+Shift+P"
  }
}
```

Key rules (validated by `scripts/scan-plugins.py`):
- `id`: lowercase `[a-z0-9][a-z0-9_-]{0,63}`; must be unique.
- Declare at least one of `service` or `panel`.
- All entry paths must be relative and stay inside the plugin directory (no `..` escapes or absolute paths).
- `panel.position`: `"left"`, `"right"`, `"center"`, or `"fullscreen"`.
  - `"left"` / `"right"` slide out from that screen edge and only punch out their drawer width in the Wayland layer-shell mask.
  - `"center"` / `"fullscreen"` render in the overlay slot with a click-to-dismiss scrim and `Esc` close handling.
- `panel.keyboardFocus`: `"exclusive"` (default, required for text input on Wayland), `"onDemand"`, or `"none"`.

See [references/api-reference.md](./references/api-reference.md) for the complete schema and host API.

## 3. Author `Service.qml` (Optional)

`Service.qml` is instantiated **once globally** inside `PluginHost` while the plugin is enabled, and destroyed immediately when disabled.

- Root element: `Scope` or `QtObject` (never `pragma Singleton`).
- Declare `property var plugin` to receive the host context (`id`, `dir`, `dataDir`, `getSetting`, `setSetting`, `open`, `close`, `toggle`, `toast`).
- Any public JS function on the root element can be called via `PluginManager.callService(id, method, args)` or `qs -c niri-caelestia-shell ipc call plugins call <id> <method> '[...]'`.
- Custom `IpcHandler { target: "..." }` blocks are allowed inside `Service.qml` (never inside `Panel.qml`, which is lazy-loaded).
- **Cleanup contract**: stop any `Process` or `Timer` in `Component.onDestruction` so disabling the plugin leaves zero background processes or idle CPU.

## 4. Author `Panel.qml` (Optional)

`Panel.qml` is lazy-loaded per screen inside `PluginPanels` only while open or animating closed.

- Root element: `Item` (or `FocusScope`).
- Declare any of these optional injected properties you need:
  `property var plugin`, `property var service`, `property var screenState`, `property bool isOpen`, `property real availableWidth`, `property real availableHeight`.
- For `"left"` / `"right"` drawers, declare `implicitWidth: Math.round(520 * Tokens.uiScale)` (clamped to screen width by the host).
- For `"center"` overlays, declare explicit `width` and `height` clamped against `availableWidth` / `availableHeight` and scaled by `Tokens.uiScale` (do not rely on `implicitWidth` alone, or child `RowLayout`s collapse).
- Use `import qs.components`, `import qs.components.controls`, `import qs.services`, `import qs.utils`, `import Caelestia`, `import Caelestia.Config`, `import Caelestia.I18n` — never relative `../../` paths into the shell repo.

## 5. Shell Invariants (Mandatory)

1. **Per-screen scaling**: use `Tokens.*` and `Tokens.uiScale` (never global `Appearance.*` or raw `TokenConfig.sizes.*`). Convert pixel icon targets to points via `/ 1.33`.
2. **Zero-opacity mouse occlusion**: never hide popups/menus with `opacity: 0` alone — always pair with `visible: opacity > 0` and bind internal `MouseArea.enabled` to open state.
3. **Idle CPU & FBO hygiene**: gate infinite animations and timers on `visible` (`running: visible && ...`), never `layer.enabled: opacity < 1` (use `opacity > 0 && opacity < 1`), and prefer plain `Rectangle` over `StyledRect` inside high-count `ListView` delegates.
4. **No event stealing**: avoid full-panel `MouseArea` on modal cards; use `TapHandler` or child buttons.
5. **External scripts & data**: resolve bundled scripts via `plugin.dir + "/scripts/..."` and persist user data in `plugin.dataDir` (or `plugin.setSetting(key, val)` for lightweight JSON state in `plugins.json`).

## 6. IPC & Niri Keybindings

Built-in plugin IPC commands:
```bash
qs -c niri-caelestia-shell ipc call plugins list
qs -c niri-caelestia-shell ipc call plugins toggle <id>
qs -c niri-caelestia-shell ipc call plugins open <id>
qs -c niri-caelestia-shell ipc call plugins close <id>
qs -c niri-caelestia-shell ipc call plugins enable <id>
qs -c niri-caelestia-shell ipc call plugins disable <id>
qs -c niri-caelestia-shell ipc call plugins reload
qs -c niri-caelestia-shell ipc call plugins call <id> <method> '["arg1"]'
```

To bind a plugin panel in `~/.config/niri/caelestia.kdl` (or user Niri config):
```kdl
Mod+Shift+P hotkey-overlay-title="Toggle My Plugin" {
    spawn-sh "qs -c niri-caelestia-shell ipc call plugins toggle my-plugin";
}
```

## 7. Validate & Test in the Isolated Sandbox

1. **Validate manifest syntax & paths**:
   ```bash
   python3 scripts/scan-plugins.py ~/.config/caelestia/plugins
   ```
   Confirm `"valid": true` and `"error": ""`.
2. **Visual & functional check in nested Niri/Xvfb** (never restart or lock the live session):
   - Point `CAELESTIA_PLUGINS_DIR` to a temp test directory (or `~/.config/caelestia/plugins`) and `CAELESTIA_PLUGINS_STATE` to a temp `plugins.json` so live state stays untouched.
   - Follow `AGENTS.md` → *Isolated visual tests* to launch a minimal QML harness with `PluginHost` + `PluginPanels` (or Nexus `PluginsPage`) under `xvfb-run` + `niri --session` + `qs -p`.
   - Verify: zero QML warnings/errors, clean rendering at `1.0x` and `1.5x`/`native`, `Panel.qml` opens and closes cleanly, and disabling stops `Service.qml` immediately.
   - Visually inspect captured PNGs and delete the `/tmp/caelestia-*` directory when done.
