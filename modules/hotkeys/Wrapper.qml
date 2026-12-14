pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

FocusScope {
    id: root

    required property PersistentProperties visibilities

    anchors.fill: parent

    visible: opacity > 0
    opacity: (visibilities?.hotkeys ?? false) ? 1.0 : 0.0
    focus: visibilities?.hotkeys ?? false

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }

    Keys.onPressed: event => {
        if (content.item && typeof content.item.handleKeyPress === "function")
            content.item.handleKeyPress(event);
    }

    // Semi-transparent scrim background to dim other contents
    Rectangle {
        anchors.fill: parent
        color: Colours.palette.m3scrim
        opacity: 0.6
    }

    // Click outside to close
    MouseArea {
        anchors.fill: parent
        enabled: root.visible
        onClicked: {
            root.visibilities.hotkeys = false;
        }
    }

    Loader {
        id: content
        anchors.centerIn: parent
        focus: true
        active: (root.visibilities?.hotkeys ?? false) || root.visible

        sourceComponent: Content {
            visibilities: root.visibilities
            availableWidth: root.width
            availableHeight: root.height
        }
    }
}
