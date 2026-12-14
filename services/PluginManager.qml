pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.utils

Singleton {
    id: root

    readonly property string _rootPath: Paths.toLocalFile(Qt.resolvedUrl(".."))
    readonly property string pluginsDir: Quickshell.env("CAELESTIA_PLUGINS_DIR") || `${Paths.config}/plugins`
    readonly property string statePath: Quickshell.env("CAELESTIA_PLUGINS_STATE") || `${Paths.config}/plugins.json`
    readonly property bool masterEnabled: GlobalConfig.extra ? GlobalConfig.extra.plugins : true

    property var _rawPlugins: []
    property var _enabledMap: ({})
    property var _settingsMap: ({})
    property var _runtimeErrors: ({})
    property var _services: ({})
    property bool _stateLoaded: false

    property bool scanning: false
    property string scanError: ""
    property int serviceRevision: 0
    property int settingsRevision: 0

    property var plugins: []
    property var enabledServicePlugins: []
    property var groupedPlugins: []
    property int loadedCount: 0

    signal pluginsReloaded()
    signal pluginStateChanged(string pluginId, bool enabled)
    signal pluginSettingChanged(string pluginId, string key, var value)

    function slotForPosition(position: string): string {
        if (position === "left")
            return "pluginLeft";
        if (position === "right")
            return "pluginRight";
        return "pluginOverlay";
    }

    function getPlugin(id: string): var {
        for (let i = 0; i < plugins.length; i++) {
            if (plugins[i].id === id)
                return plugins[i];
        }
        return null;
    }

    function isEnabled(id: string): bool {
        if (!masterEnabled)
            return false;
        const p = getPlugin(id);
        return p ? (p.valid && p.enabled) : false;
    }

    function getService(id: string): var {
        // Touch serviceRevision so QML bindings re-evaluate when services load/unload
        void root.serviceRevision;
        return root._services[id] ?? null;
    }

    function registerService(id: string, instance: var): void {
        if (!id)
            return;
        const next = Object.assign({}, root._services);
        next[id] = instance;
        root._services = next;
        root.setRuntimeError(id, "");
        root.serviceRevision++;
    }

    function unregisterService(id: string, instance: var): void {
        if (!id || !root._services[id])
            return;
        if (instance && root._services[id] !== instance)
            return;
        const next = Object.assign({}, root._services);
        delete next[id];
        root._services = next;
        root.serviceRevision++;
    }

    function setRuntimeError(id: string, message: string): void {
        if (!id)
            return;
        const current = root._runtimeErrors[id] ?? "";
        const nextMsg = message ?? "";
        if (current === nextMsg)
            return;
        const next = Object.assign({}, root._runtimeErrors);
        if (nextMsg)
            next[id] = nextMsg;
        else
            delete next[id];
        root._runtimeErrors = next;
        Qt.callLater(root._rebuildPlugins);
    }

    function getSettings(id: string): var {
        void root.settingsRevision;
        return Object.assign({}, root._settingsMap[id] ?? {});
    }

    function getSetting(id: string, key: string, fallback: var): var {
        void root.settingsRevision;
        const bag = root._settingsMap[id];
        if (bag && Object.prototype.hasOwnProperty.call(bag, key))
            return bag[key];
        return fallback;
    }

    function setSetting(id: string, key: string, value: var): void {
        if (!id || !key)
            return;
        const nextAll = Object.assign({}, root._settingsMap);
        const nextBag = Object.assign({}, nextAll[id] ?? {});
        nextBag[key] = value;
        nextAll[id] = nextBag;
        root._settingsMap = nextAll;
        root.settingsRevision++;
        root._saveState();
        root.pluginSettingChanged(id, key, value);
    }

    function setEnabled(id: string, enabled: bool): void {
        const p = getPlugin(id);
        if (!p || !p.valid)
            return;
        const next = Object.assign({}, root._enabledMap);
        next[id] = !!enabled;
        root._enabledMap = next;
        if (!enabled)
            closeOnAllScreens(id);
        root._saveState();
        root._rebuildPlugins();
        root.pluginStateChanged(id, !!enabled);
    }

    function _allScreenStates(): var {
        const list = [];
        const seen = new Set();
        const active = ShellState.forActive();
        if (active) {
            list.push(active);
            seen.add(active);
        }
        const screens = Screens.screens ?? [];
        for (let i = 0; i < screens.length; i++) {
            const st = ShellState.forScreen(screens[i]);
            if (st && !seen.has(st)) {
                list.push(st);
                seen.add(st);
            }
        }
        return list;
    }

    function open(id: string, targetState: var): bool {
        const p = getPlugin(id);
        if (!p) {
            Toaster.toast(qsTr("Plugin not found"), qsTr("No plugin with id '%1'").arg(id), "extension_off", Toast.Warning);
            return false;
        }
        if (!p.valid) {
            Toaster.toast(qsTr("Plugin failed to load"), p.error || id, "error", Toast.Error);
            return false;
        }
        if (!masterEnabled || !p.enabled) {
            Toaster.toast(qsTr("%1 disabled").arg(p.name), qsTr("Enable it in Settings → Plugins"), p.icon || "extension", Toast.Warning);
            return false;
        }
        if (!p.hasPanel) {
            Toaster.toast(p.name, qsTr("This plugin does not provide a panel"), p.icon || "extension", Toast.Info);
            return false;
        }

        const st = targetState ?? ShellState.forActive();
        if (!st)
            return false;
        const slot = slotForPosition(p.panelPosition);
        st[slot] = id;
        return true;
    }

    function close(id: string, targetState: var): void {
        const st = targetState ?? ShellState.forActive();
        if (!st)
            return;
        if (st.pluginLeft === id)
            st.pluginLeft = "";
        if (st.pluginRight === id)
            st.pluginRight = "";
        if (st.pluginOverlay === id)
            st.pluginOverlay = "";
    }

    function closeOnAllScreens(id: string): void {
        const states = _allScreenStates();
        for (let i = 0; i < states.length; i++) {
            const st = states[i];
            if (st.pluginLeft === id)
                st.pluginLeft = "";
            if (st.pluginRight === id)
                st.pluginRight = "";
            if (st.pluginOverlay === id)
                st.pluginOverlay = "";
        }
    }

    function closeAll(targetState: var): void {
        const st = targetState ?? ShellState.forActive();
        if (!st)
            return;
        st.pluginLeft = "";
        st.pluginRight = "";
        st.pluginOverlay = "";
    }

    function closeAllOnAllScreens(): void {
        const states = _allScreenStates();
        for (let i = 0; i < states.length; i++) {
            states[i].pluginLeft = "";
            states[i].pluginRight = "";
            states[i].pluginOverlay = "";
        }
    }

    function isOpen(id: string, targetState: var): bool {
        const st = targetState ?? ShellState.forActive();
        if (!st || !id)
            return false;
        return st.pluginLeft === id || st.pluginRight === id || st.pluginOverlay === id;
    }

    function toggle(id: string, targetState: var): bool {
        const st = targetState ?? ShellState.forActive();
        if (!st)
            return false;
        if (isOpen(id, st)) {
            close(id, st);
            return false;
        }
        return open(id, st);
    }

    function callService(id: string, method: string, args: var): var {
        const svc = root._services[id];
        if (!svc)
            return { ok: false, error: `Service not running for plugin '${id}'` };
        if (typeof svc[method] !== "function")
            return { ok: false, error: `Method '${method}' not found on plugin '${id}' service` };
        try {
            const argList = Array.isArray(args) ? args : (args === undefined ? [] : [args]);
            const res = svc[method].apply(svc, argList);
            return { ok: true, result: res };
        } catch (e) {
            return { ok: false, error: String(e) };
        }
    }

    function createContext(id: string): var {
        const p = getPlugin(id);
        if (!p)
            return null;
        return {
            id: p.id,
            name: p.name,
            version: p.version,
            dir: p.dir,
            dataDir: p.dataDir,
            legacyDataDir: `${Paths.config}/data`,
            icon: p.icon,
            panelPosition: p.panelPosition,
            getSettings: () => root.getSettings(id),
            getSetting: (key, fallback) => root.getSetting(id, key, fallback),
            setSetting: (key, value) => root.setSetting(id, key, value),
            open: () => root.open(id, null),
            close: () => root.close(id, null),
            toggle: () => root.toggle(id, null),
            isOpen: () => root.isOpen(id, null),
            callService: (method, args) => root.callService(id, method, args),
            toast: (title, message, icon, type) => Toaster.toast(title, message, icon || p.icon || "extension", type ?? Toast.Info)
        };
    }

    function reload(): void {
        if (scanProc.running)
            return;
        root.scanning = true;
        root.scanError = "";
        scanProc.running = true;
    }

    function _rebuildPlugins(): void {
        const list = [];
        const svcList = [];
        const groups = {};
        let enabledCount = 0;

        for (let i = 0; i < root._rawPlugins.length; i++) {
            const raw = root._rawPlugins[i];
            const hasOverride = Object.prototype.hasOwnProperty.call(root._enabledMap, raw.id);
            const userEnabled = hasOverride ? !!root._enabledMap[raw.id] : !!raw.defaultEnabled;
            const effectiveEnabled = raw.valid && root.masterEnabled && userEnabled;
            const runtimeErr = root._runtimeErrors[raw.id] ?? "";
            const entry = Object.assign({}, raw, {
                userEnabled: userEnabled,
                enabled: effectiveEnabled,
                runtimeError: runtimeErr,
                dataDir: `${Paths.config}/data/plugins/${raw.id}`
            });
            list.push(entry);

            if (effectiveEnabled) {
                enabledCount++;
                if (entry.hasService)
                    svcList.push(entry);
            }

            const cat = entry.category || "Installed";
            if (!groups[cat])
                groups[cat] = [];
            groups[cat].push(entry);
        }

        const grouped = Object.keys(groups).sort((a, b) => a.localeCompare(b)).map(cat => ({
            category: cat,
            items: groups[cat]
        }));

        root.plugins = list;
        const prevSvcKey = (root.enabledServicePlugins ?? []).map(p => `${p.id}:${p.serviceUrl}`).join("|");
        const nextSvcKey = svcList.map(p => `${p.id}:${p.serviceUrl}`).join("|");
        if (prevSvcKey !== nextSvcKey)
            root.enabledServicePlugins = svcList;
        root.groupedPlugins = grouped;
        root.loadedCount = enabledCount;
    }

    function _saveState(): void {
        const payload = JSON.stringify({
            enabled: root._enabledMap,
            settings: root._settingsMap
        }, null, 2);
        const dir = root.statePath.substring(0, root.statePath.lastIndexOf("/"));
        if (dir)
            Quickshell.execDetached(["mkdir", "-p", dir]);
        stateFile.setText(payload + "\n");
    }

    onMasterEnabledChanged: {
        if (!masterEnabled)
            closeAllOnAllScreens();
        _rebuildPlugins();
    }

    Component.onCompleted: {
        stateFile.reload();
        reload();
    }

    FileView {
        id: stateFile

        path: root.statePath

        onLoaded: {
            try {
                const parsed = JSON.parse(stateFile.text());
                if (parsed && typeof parsed === "object") {
                    if (parsed.enabled && typeof parsed.enabled === "object")
                        root._enabledMap = parsed.enabled;
                    if (parsed.settings && typeof parsed.settings === "object")
                        root._settingsMap = parsed.settings;
                }
            } catch (e) {
                console.warn("[PluginManager] Failed to parse plugins.json:", e);
            }
            root._stateLoaded = true;
            root._rebuildPlugins();
        }

        onLoadFailed: {
            root._stateLoaded = true;
            root._rebuildPlugins();
        }
    }

    Process {
        id: scanProc

        command: ["python3", `${root._rootPath}/scripts/scan-plugins.py`, root.pluginsDir]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text.trim() || "[]");
                    root._rawPlugins = Array.isArray(parsed) ? parsed : [];
                    root.scanError = "";
                } catch (e) {
                    console.warn("[PluginManager] Scan JSON parse failed:", e);
                    root.scanError = String(e);
                    root._rawPlugins = [];
                }
                root._rebuildPlugins();
                root.scanning = false;
                root.pluginsReloaded();
            }
        }

        onExited: code => {
            if (code !== 0) {
                root.scanError = `Scanner exited with code ${code}`;
                root.scanning = false;
            }
        }
    }
}
