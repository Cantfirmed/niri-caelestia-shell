# Caelestia Plugin API & Styling Reference

## 1. Environment Variables & File Paths

| Variable / Path | Default | Purpose |
|-----------------|---------|---------|
| `CAELESTIA_PLUGINS_DIR` | `~/.config/caelestia/plugins` | Root directory scanned for `<id>/manifest.json` |
| `CAELESTIA_PLUGINS_STATE` | `~/.config/caelestia/plugins.json` | Persisted `{ "enabled": {...}, "settings": {...} }` |
| `plugin.dataDir` | `~/.config/caelestia/data/plugins/<id>` | Recommended per-plugin data directory |
| `GlobalConfig.extra.plugins` | `true` (in `shell.json`) | Global master switch for all drop-in plugins |

## 2. Full `manifest.json` Schema

| Field | Type | Required | Default | Notes |
|-------|------|----------|---------|-------|
| `id` | string | No | folder name | Must match `^[a-z0-9][a-z0-9_-]{0,63}$`; unique across plugins |
| `name` | string | No | `id` | Display title in Nexus → Plugins and toasts |
| `version` | string | No | `""` | Semver or short tag displayed in Nexus → Plugins |
| `description` | string | No | `""` | Subtitle in Nexus → Plugins |
| `author` | string | No | `""` | Author or repo attribution |
| `category` | string | No | `"Installed"` | Section header grouping in Nexus → Plugins |
| `icon` | string | No | `"extension"` | Material Symbols Rounded glyph name |
| `defaultEnabled` | bool | No | `true` | Initial state when no override exists in `plugins.json` |
| `service` | string | Conditional | `""` | Relative path to `Service.qml` (required if `panel` omitted) |
| `panel` | string \| object | Conditional | `null` | Relative path string or object below (required if `service` omitted) |
| `panel.entry` | string | Yes (if object) | — | Relative path to `Panel.qml` |
| `panel.position` | string | No | `"center"` | `"left"`, `"right"`, `"center"`, or `"fullscreen"` |
| `panel.keyboardFocus` | string | No | `"exclusive"` | `"exclusive"`, `"onDemand"`, or `"none"` |
| `panel.shortcutHint` | string | No | `""` | Optional hint appended to Nexus card description |

## 3. Injected `plugin` Context Object

Both `Service.qml` and `Panel.qml` receive `property var plugin`:

| Property / Method | Signature / Type | Description |
|-------------------|------------------|-------------|
| `plugin.id` | `string` | Validated plugin ID |
| `plugin.name` | `string` | Display name from manifest |
| `plugin.version` | `string` | Version string from manifest |
| `plugin.dir` | `string` | Absolute filesystem path to plugin folder |
| `plugin.dataDir` | `string` | Per-plugin data path (`~/.config/caelestia/data/plugins/<id>`) |
| `plugin.legacyDataDir` | `string` | Shared shell data dir (`~/.config/caelestia/data`) |
| `plugin.icon` | `string` | Manifest icon name |
| `plugin.panelPosition` | `string` | Manifest `panel.position` |
| `plugin.getSettings()` | `() => object` | Shallow copy of persisted plugin settings |
| `plugin.getSetting(key, fallback)` | `(string, var) => var` | Read one persisted setting with default fallback |
| `plugin.setSetting(key, value)` | `(string, var) => void` | Persist setting to `plugins.json` and emit `pluginSettingChanged` |
| `plugin.open()` | `() => bool` | Open this plugin's panel on the active screen |
| `plugin.close()` | `() => void` | Close this plugin's panel on the active screen |
| `plugin.toggle()` | `() => bool` | Toggle this plugin's panel on the active screen |
| `plugin.isOpen()` | `() => bool` | True if open on the active screen |
| `plugin.callService(method, args)` | `(string, array) => {ok, result?, error?}` | Invoke a method on this plugin's live `Service.qml` |
| `plugin.toast(title, msg, icon?, type?)` | `void` | Show a shell toast (`Toast.Info`, `Toast.Success`, `Toast.Warning`, `Toast.Error`) |

## 4. Additional Properties Injected into `Panel.qml`

Declare only the ones you use (the host guards each assignment with `"prop" in item`):

- `property var service`: live instance of this plugin's `Service.qml` (reactive binding; `null` if no service or disabled).
- `property var screenState`: per-screen `ScreenState` instance.
- `property bool isOpen`: reactive boolean (`true` while open, `false` while animating closed).
- `property real availableWidth` / `property real availableHeight`: inner panel bounds (screen size minus bar & border thickness).

## 5. `PluginManager` Singleton API (`import qs.services`)

- `PluginManager.plugins` — list of all discovered plugin descriptors (valid + errored).
- `PluginManager.loadedCount` — count of valid enabled plugins (also shown in Nexus → About).
- `PluginManager.getPlugin(id)` / `PluginManager.isEnabled(id)` / `PluginManager.getService(id)`
- `PluginManager.open(id, screenState?)` / `close(id, screenState?)` / `toggle(id, screenState?)` / `closeAll(screenState?)`
- `PluginManager.setEnabled(id, enabled)` / `PluginManager.reload()`
- `PluginManager.callService(id, method, args)`
- Signals: `pluginsReloaded()`, `pluginStateChanged(pluginId, enabled)`, `pluginSettingChanged(pluginId, key, value)`

## 6. Available QML Imports & Core Components

External plugins loaded by Quickshell have full access to the shell's modules:

```qml
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Caelestia           // Toaster, Toast, CUtils
import Caelestia.Config    // GlobalConfig, Tokens, Anim, CAnim
import Caelestia.I18n      // Tr, Units
import Caelestia.Images    // CachingImageProvider
import qs.components       // StyledRect, StyledText, MaterialIcon, StateLayer
import qs.components.controls // IconButton, TextButton, SearchBar, StyledSwitch, StyledScrollBar
import qs.services         // Colours, PluginManager, Compositor, ShellState, Audio, ...
import qs.utils            // Paths, Icons
```

### Styling Tokens Cheatsheet

- **Colours**: `Colours.palette.m3surface`, `m3surfaceContainer`, `m3surfaceContainerHigh`, `m3onSurface`, `m3onSurfaceVariant`, `m3primary`, `m3onPrimary`, `m3secondaryContainer`, `m3outline`, `m3outlineVariant`, `m3error`, `m3scrim`.
- **Spacing & Padding**: `Tokens.spacing.extraSmall`, `small`, `normal`, `medium`, `large`; `Tokens.padding.small`, `normal`, `medium`, `large`, `largeIncreased`.
- **Rounding**: `Tokens.rounding.small`, `normal`, `large`, `extraLarge`, `full`.
- **Fonts**: `Tokens.font.title.medium`, `Tokens.font.body.small`, `Tokens.font.body.medium`, `Tokens.font.label.small`, `Tokens.font.mono.small`, `Tokens.font.icon.medium`.
- **Scale factor**: `Tokens.uiScale` (multiply custom pixel widths/heights by `Tokens.uiScale`).

## 7. Wayland Slots, Masking & Focus Behavior

| `panel.position` | `ScreenState` Slot | Wayland Mask | Closing Behavior |
|------------------|--------------------|--------------|------------------|
| `"left"` | `pluginLeft` | Only the left drawer rect is subtracted from the click-through mask | `Esc` or `plugin.close()` |
| `"right"` | `pluginRight` | Only the right drawer rect is subtracted from the click-through mask | `Esc` or `plugin.close()` |
| `"center"` | `pluginOverlay` | Fullscreen overlay with dim scrim | Click scrim, `Esc`, or `plugin.close()` |
| `"fullscreen"` | `pluginOverlay` | Fullscreen overlay with dim scrim | `Esc` or `plugin.close()` |

- Switching a window to fullscreen automatically clears `pluginLeft`, `pluginRight`, and `pluginOverlay`.
- `left` and `right` plugins can be open simultaneously without blocking apps in the middle of the screen.

## 8. Common Gotchas

- **Don't call `QsWindow.window.requestActivate()`** — `QsWindow.window` is a `WaylandPanelInterface` proxy without `requestActivate()`. Use `targetItem.window` guarded with `typeof win.requestActivate === "function"`.
- **Don't use `event: KeyEvent` in custom JS helper methods** under `pragma ComponentBehavior: Bound` — Qt coerces forwarded events to `null`. Use `event: var`.
- **Avoid `StyledRect` inside high-count `ListView` delegates** — `StyledRect` attaches a `Behavior on color { CAnim {} }` per instance. Use plain `Rectangle` for dense lists.
- **No `IpcHandler` in `Panel.qml`** — `Panel.qml` is destroyed while closed, so an `IpcHandler` inside it will not exist when the user presses a shortcut. Put custom `IpcHandler`s in `Service.qml` or use the built-in `plugins` IPC target.
- **Keep `Service.qml` reload-safe** — clear timers and stop `Process` instances in `Component.onDestruction`.
