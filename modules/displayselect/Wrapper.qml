pragma ComponentBehavior: Bound

import qs.components
import Caelestia.Config
import qs.services
import qs.utils
import Quickshell
import QtQuick

Item {
    id: root

    required property PersistentProperties visibilities

    anchors.fill: parent

    visible: opacity > 0
    opacity: (visibilities?.displaySelect ?? false) ? 1.0 : 0.0

    Behavior on opacity {
        Anim {
            duration: Appearance.anim.durations.normal
        }
    }

    // Semi-transparent scrim background
    StyledRect {
        anchors.fill: parent
        color: Colours.palette.m3scrim
        opacity: 0.6
    }

    // Click outside to close
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.visibilities.displaySelect = false;
        }
    }

    Timer {
        id: executionTimer
        interval: 300 // Allow overlay to fade out completely before triggering layout change
        repeat: false
        property string pendingMode
        onTriggered: {
            Quickshell.execDetached([Paths.absolutePath("~/.config/niri/niri-display.py"), pendingMode]);
        }
    }

    Loader {
        id: content
        anchors.centerIn: parent
        active: (root.visibilities?.displaySelect ?? false) || root.visible

        sourceComponent: Content {
            visibilities: root.visibilities
            onModeSelected: mode => {
                executionTimer.pendingMode = mode;
                executionTimer.restart();
            }
        }
    }
}
