pragma ComponentBehavior: Bound

import "./kblayout"
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property PopoutState popouts
    readonly property Popout currentPopout: content.children.find(c => c.shouldBeActive) ?? null
    readonly property Item current: currentPopout?.item ?? null

    readonly property var trayItemsToIndices: SystemTray.items.values.filter(i => i.status !== Status.Passive && !GlobalConfig.bar.tray.hiddenIcons.includes(i.id)).reduce((acc, item, i) => {
        acc[item.id] = i;
        return acc;
    }, {})

    implicitWidth: currentPopout ? (currentPopout.status === Loader.Loading ? currentPopout.placeholderWidth : currentPopout.implicitWidth) + Tokens.padding.large * 2 : 0
    implicitHeight: currentPopout ? (currentPopout.status === Loader.Loading ? currentPopout.placeholderHeight : currentPopout.implicitHeight) + Tokens.padding.large * 2 : 0

    Item {
        id: loadingSkeleton
        z: 1

        anchors.centerIn: content
        width: root.currentPopout?.placeholderWidth ?? 0
        height: root.currentPopout?.placeholderHeight ?? 0
        visible: root.popouts.hasCurrent && root.currentPopout?.status === Loader.Loading

        StyledRect {
            anchors.fill: parent
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainer
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - Tokens.padding.large * 2
            spacing: Tokens.spacing.medium

            Repeater {
                model: ["battery", "activewindow", "lockstatus"].includes(root.currentPopout?.name) ? 2 : 6

                Row {
                    required property int index

                    spacing: Tokens.spacing.medium
                    width: parent.width

                    StyledRect {
                        width: Tokens.sizes.bar.innerWidth
                        height: width
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3surfaceContainerHighest
                    }

                    StyledRect {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.sizes.bar.innerWidth - parent.spacing
                        height: index === 0 ? Tokens.padding.medium : Tokens.padding.small
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3surfaceContainerHighest
                    }
                }
            }
        }
    }

    Item {
        id: content

        anchors.fill: parent
        anchors.margins: Tokens.padding.large

        Popout {
            name: "activewindow"
            sourceComponent: ActiveWindow {
                popouts: root.popouts
            }
        }

        Popout {
            id: networkPopout

            name: "network"
            sourceComponent: Network {
                popouts: root.popouts
                view: Nmcli.activeEthernet ? "ethernet" : "wireless"
            }
        }

        Popout {
            id: passwordPopout

            name: "wirelesspassword"
            sourceComponent: WirelessPassword {
                id: passwordComponent

                popouts: root.popouts
                network: (networkPopout.item as Network)?.passwordNetwork ?? null
            }

            Connections {
                function onCurrentNameChanged() {
                    // Update network immediately when password popout becomes active
                    if (root.popouts.currentName === "wirelesspassword") {
                        // Set network immediately if available
                        if ((networkPopout.item as Network)?.passwordNetwork) {
                            if (passwordPopout.item) {
                                (passwordPopout.item as WirelessPassword).network = (networkPopout.item as Network).passwordNetwork;
                            }
                        }
                        // Also try after a short delay in case networkPopout.item wasn't ready
                        Qt.callLater(() => {
                            if (passwordPopout.item && (networkPopout.item as Network)?.passwordNetwork) {
                                (passwordPopout.item as WirelessPassword).network = (networkPopout.item as Network).passwordNetwork;
                            }
                        });
                    }
                }

                target: root.popouts
            }

            Connections {
                function onItemChanged() {
                    // When network popout loads, update password popout if it's active
                    if (root.popouts.currentName === "wirelesspassword" && passwordPopout.item) {
                        Qt.callLater(() => {
                            if ((networkPopout.item as Network)?.passwordNetwork) {
                                (passwordPopout.item as WirelessPassword).network = (networkPopout.item as Network).passwordNetwork;
                            }
                        });
                    }
                }

                target: networkPopout
            }
        }

        Popout {
            name: "vpn"
            sourceComponent: Vpn {
                popouts: root.popouts
            }
        }

        Popout {
            name: "bluetooth"
            sourceComponent: Bluetooth {
                popouts: root.popouts
            }
        }

        Popout {
            name: "btcodec"
            sourceComponent: BluetoothCodec {
                popouts: root.popouts
            }
        }

        Popout {
            name: "battery"
            sourceComponent: Battery {}
        }

        Popout {
            name: "audio"
            sourceComponent: AudioPopout {
                popouts: root.popouts
            }
        }

        Popout {
            name: "kblayout"
            sourceComponent: KbLayout {}
        }

        Popout {
            name: "lockstatus"
            sourceComponent: LockStatus {}
        }

        Repeater {
            model: ScriptModel {
                values: SystemTray.items.values.filter(i => i.hasMenu && i.status !== Status.Passive && !GlobalConfig.bar.tray.hiddenIcons.includes(i.id))
            }

            Popout {
                id: trayMenu

                required property SystemTrayItem modelData

                name: `traymenu${root.trayItemsToIndices[modelData.id]}`
                sourceComponent: trayMenuComp

                Connections {
                    function onHasCurrentChanged(): void {
                        if (root.popouts.hasCurrent && trayMenu.shouldBeActive) {
                            trayMenu.sourceComponent = null;
                            trayMenu.sourceComponent = trayMenuComp;
                        }
                    }

                    target: root.popouts
                }

                Component {
                    id: trayMenuComp

                    TrayMenu {
                        popouts: root.popouts
                        trayItem: trayMenu.modelData.menu // qmllint disable unresolved-type
                    }
                }
            }
        }
    }

    component Popout: Loader {
        id: popout

        required property string name
        readonly property bool shouldBeActive: root.popouts.currentName === name
        property bool ready: true
        readonly property bool cacheAfterFirstLoad: ["network", "bluetooth", "btcodec", "audio", "vpn", "battery", "kblayout", "lockstatus", "activewindow"].includes(name)
        property bool keepActiveAfterOpen: false
        onShouldBeActiveChanged: {
            if (shouldBeActive && cacheAfterFirstLoad)
                keepActiveAfterOpen = true;
        }
        readonly property real placeholderWidth: name === "network" || name === "vpn" ? Tokens.sizes.bar.networkWidth : name === "audio" ? Tokens.sizes.bar.audioWidth : name === "battery" ? Tokens.sizes.bar.batteryWidth : name === "kblayout" ? Tokens.sizes.bar.kbLayoutWidth : name === "bluetooth" ? Math.round(350 * Tokens.uiScale) : name === "btcodec" ? Math.round(340 * Tokens.uiScale) : name === "activewindow" ? Math.round(350 * Tokens.uiScale) : name === "lockstatus" ? Math.round(240 * Tokens.uiScale) : Math.round(300 * Tokens.uiScale)
        readonly property real placeholderHeight: name === "network" ? Math.round(500 * Tokens.uiScale) : name === "battery" || name === "activewindow" || name === "lockstatus" ? Math.round(160 * Tokens.uiScale) : Math.round(420 * Tokens.uiScale)
        asynchronous: cacheAfterFirstLoad



        anchors.centerIn: parent

        opacity: 0
        active: shouldBeActive || (cacheAfterFirstLoad && keepActiveAfterOpen)
        visible: opacity > 0
        enabled: shouldBeActive

        states: State {
            name: "active"
            when: popout.shouldBeActive

            PropertyChanges {
                popout.active: true
                popout.opacity: 1
            }
        }

        transitions: [
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        property: "opacity"
                        type: Anim.DefaultEffects
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            },
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        property: "opacity"
                        type: Anim.FastEffects
                    }
                }
            }
        ]
    }
}
