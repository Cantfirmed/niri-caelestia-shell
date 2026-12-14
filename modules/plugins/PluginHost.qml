pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    // Map of pluginId -> { url, comp, instance }
    property var _holders: ({})

    function _destroyHolder(id: string): void {
        const entry = root._holders[id];
        if (!entry)
            return;
        delete root._holders[id];
        PluginManager.unregisterService(id, entry.instance);
        if (entry.instance)
            entry.instance.destroy();
        if (entry.comp)
            entry.comp.destroy();
    }

    function _createHolder(meta: var): void {
        const id = meta.id;
        const url = meta.serviceUrl;
        if (!id || !url)
            return;

        const comp = Qt.createComponent(url, Component.PreferSynchronous, root);
        const entry = { url: url, comp: comp, instance: null };
        root._holders[id] = entry;

        const finish = () => {
            if (root._holders[id] !== entry)
                return;
            if (comp.status === Component.Error) {
                const err = comp.errorString().trim() || `Failed to load ${url}`;
                console.warn(`[PluginHost] Service error for '${id}':`, err);
                Qt.callLater(() => PluginManager.setRuntimeError(id, err));
                return;
            }
            if (comp.status !== Component.Ready)
                return;

            const ctx = PluginManager.createContext(id);
            let obj = comp.createObject(root, { plugin: ctx });
            if (!obj)
                obj = comp.createObject(root);
            if (!obj) {
                const err = comp.errorString().trim() || `Failed to instantiate service for '${id}'`;
                console.warn(`[PluginHost] Instantiation error for '${id}':`, err);
                Qt.callLater(() => PluginManager.setRuntimeError(id, err));
                return;
            }

            entry.instance = obj;
            PluginManager.registerService(id, obj);
        };

        if (comp.status === Component.Ready || comp.status === Component.Error)
            finish();
        else
            comp.statusChanged.connect(finish);
    }

    function syncServices(): void {
        const desiredList = PluginManager.enabledServicePlugins ?? [];
        const desiredMap = {};
        for (let i = 0; i < desiredList.length; i++) {
            const m = desiredList[i];
            if (m && m.id && m.serviceUrl)
                desiredMap[m.id] = m;
        }

        // Tear down services no longer enabled or whose URL changed
        const existingIds = Object.keys(root._holders);
        for (let i = 0; i < existingIds.length; i++) {
            const id = existingIds[i];
            const wanted = desiredMap[id];
            if (!wanted || root._holders[id].url !== wanted.serviceUrl)
                root._destroyHolder(id);
        }

        // Start newly enabled services without disturbing already-running ones
        const wantedIds = Object.keys(desiredMap);
        for (let i = 0; i < wantedIds.length; i++) {
            const id = wantedIds[i];
            if (!root._holders[id])
                root._createHolder(desiredMap[id]);
        }
    }

    Component.onCompleted: syncServices()

    Component.onDestruction: {
        const ids = Object.keys(root._holders);
        for (let i = 0; i < ids.length; i++)
            root._destroyHolder(ids[i]);
    }

    Connections {
        target: PluginManager

        function onEnabledServicePluginsChanged(): void {
            root.syncServices();
        }
    }
}
