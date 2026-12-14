pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property PersistentProperties visibilities

    anchors.fill: parent

    visible: opacity > 0
    opacity: (visibilities?.tutorial ?? false) ? 1.0 : 0.0

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }

    // Keep the desktop visible behind the transparent keyboard; just enough
    // tint to separate the floating keycaps and lesson card from busy content.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(Colours.palette.m3scrim.r, Colours.palette.m3scrim.g, Colours.palette.m3scrim.b, 0.3)
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (content.item && typeof content.item.focusTutorial === "function")
                content.item.focusTutorial();
        }
    }

    Loader {
        id: content

        anchors.fill: parent
        active: (root.visibilities?.tutorial ?? false) || root.visible
        sourceComponent: Content {
            visibilities: root.visibilities
            availableWidth: root.width
            availableHeight: root.height
        }
    }
}
