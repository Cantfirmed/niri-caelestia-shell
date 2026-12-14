pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter // qmllint disable unresolved-type
    readonly property bool btEnabled: adapter?.enabled ?? false
    readonly property bool btDiscovering: adapter?.discovering ?? false
    readonly property var sortedDevices: {
        const list = [...Bluetooth.devices.values]; // qmllint disable unresolved-type
        const filtered = btDiscovering ? list : list.filter(d => d.bonded || d.paired || d.connected || d.state !== BluetoothDeviceState.Disconnected); // qmllint disable unresolved-type
        return filtered.sort((a, b) => {
            const connDiff = (b.connected ? 1 : 0) - (a.connected ? 1 : 0);
            if (connDiff !== 0)
                return connDiff;
            const pairDiff = ((b.bonded || b.paired) ? 1 : 0) - ((a.bonded || a.paired) ? 1 : 0);
            if (pairDiff !== 0)
                return pairDiff;
            return (a.name || a.address || "").localeCompare(b.name || b.address || "");
        });
    }
    readonly property int connectedCount: Bluetooth.devices.values.filter(d => d.connected).length // qmllint disable unresolved-type

    readonly property real maxListHeight: {
        const winH = QsWindow.window ? QsWindow.window.height : Math.round(800 * Tokens.uiScale);
        return Math.max(Math.round(130 * Tokens.uiScale), Math.min(Math.round(310 * Tokens.uiScale), winH - Math.round(230 * Tokens.uiScale)));
    }

    property string confirmForgetAddr: ""

    implicitWidth: Math.round(350 * Tokens.uiScale)
    implicitHeight: layout.implicitHeight

    onVisibleChanged: {
        if (!visible) {
            confirmForgetAddr = "";
            confirmForgetTimer.stop();
        } else {
            BluetoothAudio.refresh();
        }
    }

    Timer {
        id: confirmForgetTimer
        interval: 4000
        repeat: false
        onTriggered: root.confirmForgetAddr = ""
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.small

        // Header: Title + status + master power switch
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.extraSmall
            spacing: Tokens.spacing.small

            StyledRect {
                implicitWidth: Math.round(34 * Tokens.uiScale)
                implicitHeight: Math.round(34 * Tokens.uiScale)
                radius: Tokens.rounding.full
                color: root.btEnabled ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHigh

                MaterialIcon {
                    anchors.centerIn: parent
                    text: !root.btEnabled ? "bluetooth_disabled" : root.connectedCount > 0 ? "bluetooth_connected" : "bluetooth"
                    color: root.btEnabled ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                    fill: root.connectedCount > 0 ? 1 : 0
                    animate: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Bluetooth")
                    font: Tokens.font.title.small
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: {
                        if (!root.btEnabled)
                            return Tr.trCtx("Off", "bluetooth adapter state");
                        if (root.connectedCount > 0)
                            return Tr.trN("%n device connected", "%n devices connected", root.connectedCount);
                        if (root.btDiscovering)
                            return Tr.tr("Scanning for devices…");
                        return Tr.trCtx("Ready", "bluetooth adapter state");
                    }
                    color: root.connectedCount > 0 ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            StyledSwitch {
                id: enabledSwitch

                checked: root.btEnabled
                onToggled: BluetoothAudio.setAdapterEnabled(checked)
            }
        }

        // Inline error / warning banner
        StyledRect {
            visible: BluetoothAudio.lastErrorMessage.length > 0
            Layout.fillWidth: true
            implicitHeight: errorRow.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.medium
            color: Colours.palette.m3errorContainer

            RowLayout {
                id: errorRow

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Tokens.padding.small
                anchors.rightMargin: Tokens.padding.extraSmall
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: "error"
                    color: Colours.palette.m3onErrorContainer
                    fontStyle: Tokens.font.icon.small
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: BluetoothAudio.lastErrorMessage
                    color: Colours.palette.m3onErrorContainer
                    font: Tokens.font.label.small
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Item {
                    implicitWidth: Math.round(24 * Tokens.uiScale)
                    implicitHeight: implicitWidth

                    StateLayer {
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3onErrorContainer
                        onClicked: BluetoothAudio.clearError()
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "close"
                        color: Colours.palette.m3onErrorContainer
                        fontStyle: Tokens.font.icon.small
                    }
                }
            }
        }

        // Divider
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Qt.alpha(Colours.palette.m3outline, 0.2)
        }

        // Disabled placeholder
        ColumnLayout {
            visible: !root.btEnabled
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "bluetooth_disabled"
                fontStyle: Tokens.font.icon.large
                color: Colours.palette.m3onSurfaceVariant
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("Bluetooth is turned off")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        // Section bar: Device count + Scan toggle pill
        RowLayout {
            visible: root.btEnabled
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: Tr.trN("%n device", "%n devices", root.sortedDevices.length)
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.medium
                elide: Text.ElideRight
            }

            StyledRect {
                radius: Tokens.rounding.full
                color: root.btDiscovering ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                implicitWidth: scanRow.implicitWidth + Tokens.padding.medium * 2
                implicitHeight: scanRow.implicitHeight + Tokens.padding.extraSmall * 2

                StateLayer {
                    radius: parent.radius
                    color: root.btDiscovering ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    onClicked: {
                        const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
                        if (adapter && adapter.enabled)
                            adapter.discovering = !adapter.discovering;
                    }
                }

                RowLayout {
                    id: scanRow

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        text: root.btDiscovering ? "bluetooth_searching" : "search"
                        fontStyle: Tokens.font.icon.small
                        color: root.btDiscovering ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                    }

                    StyledText {
                        text: root.btDiscovering ? Tr.tr("Scanning…") : Tr.tr("Scan")
                        font: Tokens.font.label.small
                        color: root.btDiscovering ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                    }
                }
            }
        }

        // Empty device state when Bluetooth is on
        ColumnLayout {
            visible: root.btEnabled && root.sortedDevices.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "devices_other"
                fontStyle: Tokens.font.icon.large
                color: Colours.palette.m3onSurfaceVariant
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.btDiscovering ? Tr.tr("Searching for devices…") : Tr.tr("No Bluetooth devices found")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        // Scrollable device list (shows ALL paired/connected/discovered devices without truncation)
        Flickable {
            id: deviceFlickable

            visible: root.btEnabled && root.sortedDevices.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(deviceCol.implicitHeight, root.maxListHeight)

            clip: true
            contentWidth: width
            contentHeight: deviceCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            ScrollBar.vertical: StyledScrollBar {
                flickable: deviceFlickable
                policy: deviceFlickable.contentHeight > deviceFlickable.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            }

            ColumnLayout {
                id: deviceCol

                width: deviceFlickable.width - (deviceFlickable.contentHeight > deviceFlickable.height ? Tokens.padding.small : 0)
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: ScriptModel {
                        values: root.sortedDevices
                    }

                    StyledRect {
                        id: device

                        required property BluetoothDevice modelData

                        readonly property string addrKey: BluetoothAudio.normalizeAddr(modelData?.address ?? "")
                        readonly property bool isConnected: modelData ? (modelData.connected || modelData.state === BluetoothDeviceState.Connected) : false // qmllint disable unresolved-type
                        readonly property bool loading: BluetoothAudio.isDeviceBusy(modelData)
                        readonly property string busyLabel: BluetoothAudio.deviceBusyLabel(modelData)
                        readonly property string devErr: BluetoothAudio.deviceError(modelData)
                        readonly property var btCard: BluetoothAudio.getCardForDevice(modelData)
                        readonly property bool isAudio: BluetoothAudio.isAudioDevice(modelData)
                        readonly property bool isActiveOut: btCard ? BluetoothAudio.isCardActiveOutput(btCard) : false
                        readonly property bool confirmingForget: root.confirmForgetAddr !== "" && root.confirmForgetAddr === addrKey

                        Layout.fillWidth: true
                        implicitHeight: Math.max(Math.round(50 * Tokens.uiScale), deviceRow.implicitHeight + Tokens.padding.small * 2)
                        radius: Tokens.rounding.medium
                        color: isConnected ? Qt.alpha(Colours.palette.m3primary, 0.12) : Colours.palette.m3surfaceContainerHigh
                        border.width: isConnected ? 1 : 0
                        border.color: isConnected ? Qt.alpha(Colours.palette.m3primary, 0.35) : "transparent"

                        StateLayer {
                            radius: parent.radius
                            disabled: device.loading
                            onClicked: BluetoothAudio.toggleDevice(device.modelData)
                        }

                        RowLayout {
                            id: deviceRow

                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: Tokens.padding.small
                            anchors.rightMargin: Tokens.padding.small
                            spacing: Tokens.spacing.small

                            // Device icon circle
                            StyledRect {
                                implicitWidth: Math.round(34 * Tokens.uiScale)
                                implicitHeight: implicitWidth
                                radius: Tokens.rounding.full
                                color: device.isConnected ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: Icons.getBluetoothIcon(device.modelData?.icon ?? "")
                                    color: device.isConnected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                                    fontStyle: Tokens.font.icon.small
                                    fill: device.isConnected ? 1 : 0
                                }
                            }

                            // Name + status subtitle (2-line layout prevents crowding/truncation)
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: device.modelData?.name || device.modelData?.address || Tr.tr("Unknown device")
                                    font: device.isConnected ? Tokens.font.body.builders.small.weight(Font.Medium).build() : Tokens.font.body.small
                                    color: device.isConnected ? Colours.palette.m3primary : Colours.palette.m3onSurface
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    font: Tokens.font.label.small
                                    elide: Text.ElideRight
                                    color: {
                                        if (device.devErr.length > 0)
                                            return Colours.palette.m3error;
                                        if (device.loading)
                                            return Colours.palette.m3primary;
                                        if (device.isConnected && device.modelData?.batteryAvailable && device.modelData.battery < 0.2)
                                            return Colours.palette.m3error;
                                        if (device.isConnected && device.isAudio && !device.btCard)
                                            return Colours.palette.m3tertiary;
                                        return Colours.palette.m3onSurfaceVariant;
                                    }
                                    text: {
                                        if (device.loading)
                                            return device.busyLabel || Tr.tr("Working…");
                                        if (device.devErr.length > 0)
                                            return device.devErr;
                                        if (device.isConnected) {
                                            const parts = [];
                                            if (device.modelData?.batteryAvailable)
                                                parts.push(Strings.percentOne(device.modelData.battery));
                                            if (device.btCard) {
                                                parts.push(device.isActiveOut ? Tr.tr("Active audio") : Tr.tr("Connected"));
                                            } else if (device.isAudio) {
                                                parts.push(Tr.tr("No audio profile"));
                                            } else {
                                                parts.push(Tr.trCtx("Connected", "bluetooth device state"));
                                            }
                                            return parts.join(" • ");
                                        }
                                        if (device.modelData?.blocked)
                                            return Tr.trCtx("Blocked", "bluetooth device state");
                                        return (device.modelData?.bonded || device.modelData?.paired)
                                            ? Tr.trCtx("Saved", "bluetooth device state")
                                            : Tr.trCtx("Not paired", "bluetooth device state");
                                    }
                                }
                            }

                            // Active codec pill (opens Headset/Codec popout for this device)
                            StyledRect {
                                visible: device.isConnected && !!device.btCard && !!device.btCard.activeCodecName
                                radius: Tokens.rounding.small
                                color: Qt.alpha(Colours.palette.m3primary, 0.16)
                                border.color: Qt.alpha(Colours.palette.m3primary, 0.4)
                                border.width: 1
                                implicitWidth: codecLabel.implicitWidth + Tokens.padding.small * 1.5
                                implicitHeight: Math.max(Math.round(22 * Tokens.uiScale), codecLabel.implicitHeight + Tokens.padding.extraSmall)

                                StateLayer {
                                    radius: parent.radius
                                    color: Colours.palette.m3primary
                                    onClicked: {
                                        BluetoothAudio.selectCardForDevice(device.modelData);
                                        root.popouts.currentName = "btcodec";
                                    }
                                }

                                StyledText {
                                    id: codecLabel
                                    anchors.centerIn: parent
                                    text: device.btCard?.activeCodecName ?? ""
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3primary
                                }
                            }

                            // Connect / Disconnect button
                            StyledRect {
                                id: connectBtn

                                implicitWidth: Math.round(30 * Tokens.uiScale)
                                implicitHeight: implicitWidth
                                radius: Tokens.rounding.full
                                color: device.isConnected ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.08)

                                CircularIndicator {
                                    anchors.centerIn: parent
                                    implicitSize: Math.round(20 * Tokens.uiScale)
                                    strokeWidth: Math.max(2, Math.round(2.2 * Tokens.uiScale))
                                    bgColour: "transparent"
                                    fgColour: device.isConnected ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                    running: device.loading
                                }

                                StateLayer {
                                    radius: parent.radius
                                    color: device.isConnected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                    disabled: device.loading
                                    onClicked: BluetoothAudio.toggleDevice(device.modelData)
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    animate: true
                                    text: device.isConnected ? "link_off" : "link"
                                    fontStyle: Tokens.font.icon.small
                                    color: device.isConnected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                    opacity: device.loading ? 0 : 1

                                    Behavior on opacity {
                                        Anim {
                                            type: Anim.DefaultEffects
                                        }
                                    }
                                }
                            }

                            // Two-step Forget button on saved disconnected devices (avoids accidental unpairing on connected rows)
                            StyledRect {
                                visible: !device.isConnected && (device.modelData?.bonded ?? false)
                                implicitWidth: Math.round(30 * Tokens.uiScale)
                                implicitHeight: implicitWidth
                                radius: Tokens.rounding.full
                                color: device.confirmingForget ? Colours.palette.m3errorContainer : "transparent"

                                StateLayer {
                                    radius: parent.radius
                                    color: device.confirmingForget ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurfaceVariant
                                    disabled: device.loading
                                    onClicked: {
                                        if (device.confirmingForget) {
                                            root.confirmForgetAddr = "";
                                            confirmForgetTimer.stop();
                                            device.modelData?.forget();
                                        } else {
                                            root.confirmForgetAddr = device.addrKey;
                                            confirmForgetTimer.restart();
                                        }
                                    }
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: device.confirmingForget ? "delete_forever" : "delete"
                                    fontStyle: Tokens.font.icon.small
                                    color: device.confirmingForget ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurfaceVariant
                                }
                            }
                        }

                        Behavior on color {
                            CAnim {}
                        }
                    }
                }
            }
        }

        // Footer actions
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.extraSmall
            spacing: Tokens.spacing.small

            IconTextButton {
                Layout.fillWidth: true
                inactiveColour: Colours.palette.m3primaryContainer
                inactiveOnColour: Colours.palette.m3onPrimaryContainer
                verticalPadding: Tokens.padding.extraSmall
                text: Tr.tr("Open settings")
                icon: "settings"

                onClicked: root.popouts.detachRequested("bluetooth")
            }

            IconTextButton {
                visible: BluetoothAudio.hasBluetoothAudio
                inactiveColour: Colours.palette.m3surfaceContainerHigh
                inactiveOnColour: Colours.palette.m3onSurface
                verticalPadding: Tokens.padding.extraSmall
                text: Tr.tr("Codecs")
                icon: "headphones"

                onClicked: root.popouts.currentName = "btcodec"
            }
        }
    }
}
