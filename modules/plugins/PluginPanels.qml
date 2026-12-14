pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property ScreenState screenState

    readonly property alias leftSlot: leftSlot
    readonly property alias rightSlot: rightSlot
    readonly property alias overlaySlot: overlaySlot

    readonly property bool hasOpenPanel: leftSlot.isOpen || rightSlot.isOpen || overlaySlot.isOpen
    readonly property bool wantsExclusiveFocus: leftSlot.wantsExclusiveFocus || rightSlot.wantsExclusiveFocus || overlaySlot.wantsExclusiveFocus
    readonly property bool wantsOnDemandFocus: leftSlot.wantsOnDemandFocus || rightSlot.wantsOnDemandFocus || overlaySlot.wantsOnDemandFocus

    component DrawerSlot: FocusScope {
        id: slot

        required property string edge // "left" or "right"
        required property string pluginId

        property string lastPluginId: ""

        readonly property var pluginMeta: lastPluginId ? PluginManager.getPlugin(lastPluginId) : null
        readonly property bool isOpen: pluginId !== "" && !!PluginManager.getPlugin(pluginId) && PluginManager.isEnabled(pluginId)
        readonly property bool wantsExclusiveFocus: isOpen && (pluginMeta?.keyboardFocus ?? "exclusive") === "exclusive"
        readonly property bool wantsOnDemandFocus: isOpen && (pluginMeta?.keyboardFocus ?? "exclusive") === "onDemand"
        readonly property real targetWidth: {
            const raw = panelLoader.item && panelLoader.item.implicitWidth > 0 ? panelLoader.item.implicitWidth : Math.round(600 * Tokens.uiScale);
            return Math.max(Math.round(280 * Tokens.uiScale), Math.min(root.width, raw));
        }

        onPluginIdChanged: {
            if (pluginId !== "")
                lastPluginId = pluginId;
        }

        onVisibleChanged: {
            if (!visible && !isOpen)
                lastPluginId = "";
        }

        visible: width > 0
        clip: true
        focus: isOpen
        implicitWidth: isOpen ? targetWidth : 0
        implicitHeight: root.height

        Keys.onEscapePressed: event => {
            if (slot.isOpen) {
                PluginManager.close(slot.pluginId, root.screenState);
                event.accepted = true;
            }
        }

        Behavior on implicitWidth {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        Loader {
            id: panelLoader

            readonly property bool shouldLoad: slot.isOpen || slot.visible

            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: slot.edge === "left" ? parent.left : undefined
            anchors.right: slot.edge === "right" ? parent.right : undefined
            width: slot.targetWidth

            active: shouldLoad && !!slot.pluginMeta && slot.pluginMeta.hasPanel && slot.pluginMeta.enabled
            source: active ? (slot.pluginMeta?.panelUrl ?? "") : ""

            onStatusChanged: {
                const pid = slot.lastPluginId;
                const url = slot.pluginMeta?.panelUrl ?? "";
                if (status === Loader.Error && pid) {
                    Qt.callLater(() => PluginManager.setRuntimeError(pid, `Failed to load panel: ${url}`));
                } else if (status === Loader.Ready && pid) {
                    Qt.callLater(() => PluginManager.setRuntimeError(pid, ""));
                }
            }

            onLoaded: {
                if (!item || !slot.lastPluginId)
                    return;
                const ctx = PluginManager.createContext(slot.lastPluginId);
                if ("plugin" in item)
                    item.plugin = ctx;
                if ("service" in item)
                    item.service = PluginManager.getService(slot.lastPluginId);
                if ("screenState" in item)
                    item.screenState = root.screenState;
                if ("visibilities" in item)
                    item.visibilities = root.screenState;
                if ("isOpen" in item)
                    item.isOpen = slot.isOpen;
                if ("availableWidth" in item)
                    item.availableWidth = root.width;
                if ("availableHeight" in item)
                    item.availableHeight = root.height;
            }
        }

        Binding {
            target: panelLoader.item
            property: "service"
            value: slot.lastPluginId ? PluginManager.getService(slot.lastPluginId) : null
            when: panelLoader.item !== null && ("service" in panelLoader.item)
        }

        Binding {
            target: panelLoader.item
            property: "isOpen"
            value: slot.isOpen
            when: panelLoader.item !== null && ("isOpen" in panelLoader.item)
        }

        Binding {
            target: panelLoader.item
            property: "availableWidth"
            value: root.width
            when: panelLoader.item !== null && ("availableWidth" in panelLoader.item)
        }

        Binding {
            target: panelLoader.item
            property: "availableHeight"
            value: root.height
            when: panelLoader.item !== null && ("availableHeight" in panelLoader.item)
        }
    }

    DrawerSlot {
        id: leftSlot

        edge: "left"
        pluginId: root.screenState ? root.screenState.pluginLeft : ""

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
    }

    DrawerSlot {
        id: rightSlot

        edge: "right"
        pluginId: root.screenState ? root.screenState.pluginRight : ""

        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
    }

    FocusScope {
        id: overlaySlot

        readonly property string pluginId: root.screenState ? root.screenState.pluginOverlay : ""
        property string lastPluginId: ""

        readonly property var pluginMeta: lastPluginId ? PluginManager.getPlugin(lastPluginId) : null
        readonly property bool isOpen: pluginId !== "" && !!PluginManager.getPlugin(pluginId) && PluginManager.isEnabled(pluginId)
        readonly property bool isFullscreen: (pluginMeta?.panelPosition ?? "center") === "fullscreen"
        readonly property bool wantsExclusiveFocus: isOpen && (pluginMeta?.keyboardFocus ?? "exclusive") === "exclusive"
        readonly property bool wantsOnDemandFocus: isOpen && (pluginMeta?.keyboardFocus ?? "exclusive") === "onDemand"

        onPluginIdChanged: {
            if (pluginId !== "")
                lastPluginId = pluginId;
        }

        onVisibleChanged: {
            if (!visible && !isOpen)
                lastPluginId = "";
        }

        anchors.fill: parent
        visible: opacity > 0
        opacity: isOpen ? 1 : 0
        focus: isOpen

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        Keys.onEscapePressed: event => {
            if (overlaySlot.isOpen) {
                PluginManager.close(overlaySlot.pluginId, root.screenState);
                event.accepted = true;
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Colours.palette.m3scrim, overlaySlot.isFullscreen ? 0.65 : 0.48)

            MouseArea {
                anchors.fill: parent
                enabled: overlaySlot.visible && overlaySlot.isOpen
                onClicked: PluginManager.close(overlaySlot.pluginId, root.screenState)
            }
        }

        Loader {
            id: overlayLoader

            anchors.fill: overlaySlot.isFullscreen ? parent : undefined
            anchors.centerIn: overlaySlot.isFullscreen ? undefined : parent

            active: (overlaySlot.isOpen || overlaySlot.visible) && !!overlaySlot.pluginMeta && overlaySlot.pluginMeta.hasPanel && overlaySlot.pluginMeta.enabled
            source: active ? (overlaySlot.pluginMeta?.panelUrl ?? "") : ""

            onStatusChanged: {
                const pid = overlaySlot.lastPluginId;
                const url = overlaySlot.pluginMeta?.panelUrl ?? "";
                if (status === Loader.Error && pid) {
                    Qt.callLater(() => PluginManager.setRuntimeError(pid, `Failed to load panel: ${url}`));
                } else if (status === Loader.Ready && pid) {
                    Qt.callLater(() => PluginManager.setRuntimeError(pid, ""));
                }
            }

            onLoaded: {
                if (!item || !overlaySlot.lastPluginId)
                    return;
                const ctx = PluginManager.createContext(overlaySlot.lastPluginId);
                if ("plugin" in item)
                    item.plugin = ctx;
                if ("service" in item)
                    item.service = PluginManager.getService(overlaySlot.lastPluginId);
                if ("screenState" in item)
                    item.screenState = root.screenState;
                if ("visibilities" in item)
                    item.visibilities = root.screenState;
                if ("isOpen" in item)
                    item.isOpen = overlaySlot.isOpen;
                if ("availableWidth" in item)
                    item.availableWidth = root.width;
                if ("availableHeight" in item)
                    item.availableHeight = root.height;
            }
        }

        Binding {
            target: overlayLoader.item
            property: "service"
            value: overlaySlot.lastPluginId ? PluginManager.getService(overlaySlot.lastPluginId) : null
            when: overlayLoader.item !== null && ("service" in overlayLoader.item)
        }

        Binding {
            target: overlayLoader.item
            property: "isOpen"
            value: overlaySlot.isOpen
            when: overlayLoader.item !== null && ("isOpen" in overlayLoader.item)
        }

        Binding {
            target: overlayLoader.item
            property: "availableWidth"
            value: root.width
            when: overlayLoader.item !== null && ("availableWidth" in overlayLoader.item)
        }

        Binding {
            target: overlayLoader.item
            property: "availableHeight"
            value: root.height
            when: overlayLoader.item !== null && ("availableHeight" in overlayLoader.item)
        }
    }
}
