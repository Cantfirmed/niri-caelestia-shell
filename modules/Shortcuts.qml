import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.Internal
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Compositor.hasFullscreen

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            if (!v) return;
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (screenState)
                screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (screenState)
                screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted && !root.hasFullscreen) {
                const screenState = ShellState.forActive();
                if (screenState)
                    screenState.launcher = !screenState.launcher;
            }
            root.launcherInterrupted = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (screenState) {
                if (screenState.sidebar || screenState.utilities) {
                    screenState.sidebar = false;
                    screenState.utilities = false;
                } else {
                    screenState.sidebar = true;
                }
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            if (screenState) {
                if (screenState.utilities || screenState.sidebar) {
                    screenState.utilities = false;
                    screenState.sidebar = false;
                } else {
                    screenState.utilities = true;
                }
            }
        }
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                const screenState = ShellState.forActive();
                if (screenState) {
                    if (drawer === "utilities") {
                        if (screenState.utilities || screenState.sidebar) {
                            screenState.utilities = false;
                            screenState.sidebar = false;
                        } else {
                            screenState.utilities = true;
                        }
                    } else if (drawer === "sidebar") {
                        if (screenState.sidebar || screenState.utilities) {
                            screenState.sidebar = false;
                            screenState.utilities = false;
                        } else {
                            screenState.sidebar = true;
                        }
                    } else {
                        screenState[drawer] = !screenState[drawer];
                    }
                }
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function open(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                const screenState = ShellState.forActive();
                if (screenState) {
                    if (drawer === "utilities") {
                        screenState.utilities = true;
                    } else if (drawer === "sidebar") {
                        screenState.sidebar = true;
                    } else {
                        screenState[drawer] = true;
                    }
                }
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function close(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                const screenState = ShellState.forActive();
                if (screenState) {
                    if (drawer === "utilities" || drawer === "sidebar") {
                        screenState.utilities = false;
                        screenState.sidebar = false;
                    } else {
                        screenState[drawer] = false;
                    }
                }
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            if (!screenState) return "";
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (!screenState || typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        target: "nexus"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    IpcHandler {
        target: "clipboard"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) {
                screenState.clipboardRequested = true;
                screenState.launcher = true;
            }
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState)
                screenState.launcher = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) {
                if (screenState.launcher) {
                    screenState.launcher = false;
                } else {
                    screenState.clipboardRequested = true;
                    screenState.launcher = true;
                }
            }
        }

        function clear(): void {
            Quickshell.execDetached(["cliphist", "wipe"]);
            Quickshell.execDetached(["wl-copy", "--clear"]);
            Toaster.toast(qsTr("Clipboard cleared"), qsTr("The clipboard history has been wiped."), "content_paste_off");
        }
    }

    IpcHandler {
        target: "plugins"

        function list(): string {
            return PluginManager.plugins.map(p => `${p.id}\t${p.valid ? (p.enabled ? "enabled" : "disabled") : "error"}\t${p.name}`).join("\n");
        }

        function open(id: string): void {
            PluginManager.open(id, null);
        }

        function close(id: string): void {
            PluginManager.close(id, null);
        }

        function toggle(id: string): void {
            PluginManager.toggle(id, null);
        }

        function closeAll(): void {
            PluginManager.closeAll(null);
        }

        function enable(id: string): void {
            PluginManager.setEnabled(id, true);
        }

        function disable(id: string): void {
            PluginManager.setEnabled(id, false);
        }

        function reload(): void {
            PluginManager.reload();
        }

        function call(id: string, method: string, argsJson: string): string {
            let parsed = [];
            if (argsJson && argsJson.trim().length > 0) {
                try {
                    const v = JSON.parse(argsJson);
                    parsed = Array.isArray(v) ? v : [v];
                } catch (e) {
                    return JSON.stringify({ ok: false, error: `Invalid JSON args: ${e}` });
                }
            }
            return JSON.stringify(PluginManager.callService(id, method, parsed));
        }
    }

    IpcHandler {
        target: "display"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) {
                Compositor.refreshOutputs(); // Refresh outputs on opening
                screenState.displaySelect = true;
            }
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState) {
                screenState.displaySelect = false;
            }
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) {
                if (!screenState.displaySelect) {
                    Compositor.refreshOutputs(); // Refresh outputs on opening
                }
                screenState.displaySelect = !screenState.displaySelect;
            }
        }
    }

    IpcHandler {
        target: "soundPanel"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.soundPanel = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.soundPanel = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.soundPanel = !screenState.soundPanel;
        }
    }

    IpcHandler {
        target: "shaderSelect"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.shaderSelect = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.shaderSelect = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.shaderSelect = !screenState.shaderSelect;
        }

        function preset(name: string): void {
            BiriShaders.applyPreset(name);
        }

        function toggleAll(): void {
            BiriShaders.toggleAll();
        }
    }

    IpcHandler {
        target: "hotkeys"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.hotkeys = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.hotkeys = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.hotkeys = !screenState.hotkeys;
        }
    }

    IpcHandler {
        target: "tutorial"

        function open(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.tutorial = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.tutorial = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            if (screenState) screenState.tutorial = !screenState.tutorial;
        }
    }

    // Helper property to check for external monitors
    readonly property bool hasExternalMonitor: Compositor.hasExternalMonitor

    IpcHandler {
        target: "niriLayout"

        function toggleGaps(): void {
            Compositor.toggleGaps();
        }

        function setGaps(val: int): void {
            Compositor.setGaps(val);
        }

        function getGaps(): int {
            return Compositor.gaps;
        }
    }

    IpcHandler {
        target: "vpn"

        function toggle(): void {
            VPN.toggle();
        }

        function connect(): void {
            VPN.connect();
        }

        function disconnect(): void {
            VPN.disconnect();
        }

        function isConnected(): bool {
            return VPN.connected;
        }

        function getStatus(): string {
            return VPN.status.state;
        }

        function selectProvider(index: int): void {
            VPN.setActiveProvider(index);
        }
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}

