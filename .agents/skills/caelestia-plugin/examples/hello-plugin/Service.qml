import QtQuick
import Quickshell
import Caelestia

Scope {
    id: root

    property var plugin
    property int clickCount: 0
    property string note: ""

    function increment(delta: int): int {
        const step = delta || 1;
        root.clickCount += step;
        if (root.plugin)
            root.plugin.setSetting("clickCount", root.clickCount);
        return root.clickCount;
    }

    function setNote(text: string): void {
        root.note = text;
        if (root.plugin)
            root.plugin.setSetting("note", text);
    }

    function reset(): void {
        root.clickCount = 0;
        if (root.plugin) {
            root.plugin.setSetting("clickCount", 0);
            root.plugin.toast(root.plugin.name, "Counter reset", "restart_alt", Toast.Info);
        }
    }

    Component.onCompleted: {
        if (root.plugin) {
            root.clickCount = Number(root.plugin.getSetting("clickCount", 0)) || 0;
            root.note = String(root.plugin.getSetting("note", ""));
        }
    }
}
