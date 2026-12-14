pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.images
import qs.services

WlSessionLockSurface {
    id: root

    required property WlSessionLock lock
    required property Pam pam

    readonly property alias unlocking: unlockAnim.running

    contentItem.Config.screen: screen?.name ?? ""
    contentItem.Tokens.screen: screen?.name ?? ""

    color: "transparent"

    Connections {
        function onUnlock(): void {
            unlockAnim.start();
        }

        target: root.lock
    }

    SequentialAnimation {
        id: unlockAnim

        ParallelAnimation {
            Anim {
                target: lockContent
                properties: "implicitWidth,implicitHeight"
                to: lockContent.size
            }
            Anim {
                target: lockBg
                property: "radius"
                to: lockContent.radius
            }
            Anim {
                target: content
                property: "scale"
                to: 0
            }
            Anim {
                target: content
                property: "opacity"
                to: 0
                type: Anim.StandardSmall
            }
            Anim {
                target: lockIcon
                property: "opacity"
                to: 1
                type: Anim.StandardLarge
            }
            Anim {
                target: Config.lock.useWallpaper ? null : background
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            SequentialAnimation {
                PauseAnimation {
                    duration: Tokens.anim.durations.small
                }
                Anim {
                    type: Anim.Standard
                    target: lockContent
                    property: "opacity"
                    to: 0
                }
            }
        }
        PropertyAction {
            target: root.lock
            property: "locked"
            value: false
        }
    }

    ParallelAnimation {
        id: initAnim

        running: true

        Anim {
            target: Config.lock.useWallpaper ? null : background
            property: "opacity"
            to: 1
            type: Anim.StandardLarge
        }
        SequentialAnimation {
            ParallelAnimation {
                Anim {
                    target: lockContent
                    property: "scale"
                    to: 1
                    type: Anim.FastSpatial
                }
                Anim {
                    target: lockContent
                    property: "rotation"
                    to: 360
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.standardAccel
                }
            }
            ParallelAnimation {
                Anim {
                    target: lockIcon
                    property: "rotation"
                    to: 360
                    easing: Tokens.anim.standardDecel
                }
                Anim {
                    type: Anim.DefaultEffects
                    target: lockIcon
                    property: "opacity"
                    to: 0
                }
                Anim {
                    type: Anim.DefaultEffects
                    target: content
                    property: "opacity"
                    to: 1
                }
                Anim {
                    target: content
                    property: "scale"
                    to: 1
                }
                Anim {
                    target: lockBg
                    property: "radius"
                    to: lockContent.targetRadius
                }
                Anim {
                    target: lockContent
                    property: "implicitWidth"
                    to: lockContent.targetWidth
                }
                Anim {
                    target: lockContent
                    property: "implicitHeight"
                    to: lockContent.targetHeight
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Colours.palette.m3background
    }

    Item {
        id: background

        anchors.fill: parent
        opacity: Config.lock.useWallpaper ? 1 : 0

        layer.enabled: true
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 0.8
            blurMax: 64
            blurMultiplier: 1
        }

        Loader {
            anchors.fill: parent
            sourceComponent: Config.lock.useWallpaper ? wallpaperBackground : screencopyBackground
        }
    }

    Component {
        id: screencopyBackground

        ScreencopyView {
            captureSource: root.screen
        }
    }

    Component {
        id: wallpaperBackground

        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: {
                const p = Wallpapers.current;
                if (!p) return "";
                return p.startsWith("/") ? "file://" + p : p;
            }

            sourceSize.width: root.width > 0 ? root.width / 4 : 640
            sourceSize.height: root.height > 0 ? root.height / 4 : 360

            asynchronous: false
            cache: true
            smooth: true
        }
    }

    Item {
        id: lockContent

        readonly property int maxWidth: Math.max(0, root.width - Tokens.padding.extraLarge * 2)
        readonly property int maxHeight: Math.max(0, root.height - Tokens.padding.extraLarge * 2)
        readonly property int targetHeight: Math.min(maxHeight, Math.max(Math.round(650 * Tokens.uiScale), Math.round(root.height * Tokens.sizes.lock.heightMult)))
        readonly property int targetWidth: Math.min(maxWidth, Math.round(targetHeight * Tokens.sizes.lock.ratio))
        readonly property int targetRadius: Math.min(Math.round(targetHeight / 2), Math.round(Tokens.rounding.extraLarge * 1.5))

        readonly property int rawSize: lockIcon.implicitHeight + Tokens.padding.large * 4
        readonly property int size: targetWidth > 0 && targetHeight > 0 ? Math.min(rawSize, targetWidth, targetHeight) : rawSize
        readonly property int radius: Math.min(Math.round(size / 2), Math.round(size / 4 * Tokens.rounding.scale))

        anchors.centerIn: parent
        implicitWidth: size
        implicitHeight: size

        visible: Config.lock.enabled
        rotation: 180
        scale: 0

        Binding {
            when: !initAnim.running && !unlockAnim.running
            restoreMode: Binding.RestoreNone
            target: lockContent
            property: "implicitWidth"
            value: lockContent.targetWidth
        }

        Binding {
            when: !initAnim.running && !unlockAnim.running
            restoreMode: Binding.RestoreNone
            target: lockContent
            property: "implicitHeight"
            value: lockContent.targetHeight
        }

        Binding {
            when: !initAnim.running && !unlockAnim.running
            restoreMode: Binding.RestoreNone
            target: lockBg
            property: "radius"
            value: lockContent.targetRadius
        }

        StyledRect {
            id: lockBg

            anchors.fill: parent
            color: Colours.palette.m3surface
            radius: parent.radius
            opacity: Colours.transparency.enabled ? Colours.transparency.base : 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                blurMax: 15
                shadowColor: Qt.alpha(Colours.palette.m3shadow, 0.7)
            }
        }

        MaterialIcon {
            id: lockIcon

            anchors.centerIn: parent
            text: "lock"
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(4).weight(Font.Bold).build()
            rotation: 180
        }

        Content {
            id: content

            anchors.centerIn: parent
            width: Math.max(0, lockContent.targetWidth - (Tokens.padding?.extraLargeIncreased ?? 24))
            height: Math.max(0, lockContent.targetHeight - (Tokens.padding?.extraLargeIncreased ?? 24))

            lock: root
            opacity: 0
            scale: 0
        }
    }
}
