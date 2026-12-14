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

    readonly property var card: BluetoothAudio.selectedCard
    readonly property BluetoothDevice btDevice: BluetoothAudio.getDeviceForCard(card)
    readonly property bool isActiveOut: card ? BluetoothAudio.isCardActiveOutput(card) : false
    readonly property bool deviceBusy: btDevice ? BluetoothAudio.isDeviceBusy(btDevice) : false

    readonly property real maxListHeight: {
        const winH = QsWindow.window ? QsWindow.window.height : Math.round(800 * Tokens.uiScale);
        return Math.max(Math.round(130 * Tokens.uiScale), Math.min(Math.round(310 * Tokens.uiScale), winH - Math.round(235 * Tokens.uiScale)));
    }

    implicitWidth: Math.round(340 * Tokens.uiScale)
    implicitHeight: layout.implicitHeight

    onVisibleChanged: {
        if (visible)
            BluetoothAudio.refresh();
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.small

        // Multi-headset selector when multiple Bluetooth audio cards are connected
        Flow {
            visible: BluetoothAudio.cards.length > 1
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: BluetoothAudio.cards

                StyledRect {
                    id: cardChip

                    required property var modelData
                    readonly property bool selected: root.card?.name === modelData.name

                    radius: Tokens.rounding.full
                    color: selected ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh
                    implicitWidth: Math.min(layout.width, chipLabel.implicitWidth + Tokens.padding.medium * 2)
                    implicitHeight: chipLabel.implicitHeight + Tokens.padding.extraSmall * 2

                    StateLayer {
                        radius: parent.radius
                        color: cardChip.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        onClicked: BluetoothAudio.selectedCardAddress = cardChip.modelData.address
                    }

                    StyledText {
                        id: chipLabel
                        anchors.centerIn: parent
                        width: parent.width - Tokens.padding.medium * 2
                        horizontalAlignment: Text.AlignHCenter
                        text: cardChip.modelData.description
                        font: Tokens.font.label.small
                        color: cardChip.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Header: Device Info + Active Codec Badge + Disconnect
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.extraSmall
            spacing: Tokens.spacing.small

            StyledRect {
                implicitWidth: Math.round(36 * Tokens.uiScale)
                implicitHeight: Math.round(36 * Tokens.uiScale)
                radius: Tokens.rounding.full
                color: root.card ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHigh

                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.card ? Icons.getBluetoothIcon(root.btDevice?.icon ?? "audio-headset") : "headset_off"
                    color: root.card ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                    fill: root.card ? 1 : 0
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.card ? root.card.description : Tr.tr("Bluetooth Audio")
                    font: Tokens.font.title.small
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: {
                        if (!root.card)
                            return Tr.tr("No audio device connected");
                        const parts = [];
                        if (root.btDevice?.batteryAvailable)
                            parts.push(Strings.percentOne(root.btDevice.battery));
                        if (root.isActiveOut)
                            parts.push(Tr.tr("Active audio output"));
                        else
                            parts.push(Tr.tr("Not active output"));
                        return parts.join(" • ");
                    }
                    font: Tokens.font.label.small
                    color: {
                        if (!root.card)
                            return Colours.palette.m3onSurfaceVariant;
                        if (root.btDevice?.batteryAvailable && root.btDevice.battery < 0.2)
                            return Colours.palette.m3error;
                        return root.isActiveOut ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant;
                    }
                    elide: Text.ElideRight
                }
            }

            // Active Codec Badge
            StyledRect {
                visible: !!root.card && !!root.card.activeCodecName
                radius: Tokens.rounding.small
                color: Qt.alpha(Colours.palette.m3primary, 0.15)
                border.color: Qt.alpha(Colours.palette.m3primary, 0.4)
                border.width: 1
                implicitWidth: badgeText.implicitWidth + Tokens.padding.small * 1.5
                implicitHeight: Math.max(Math.round(22 * Tokens.uiScale), badgeText.implicitHeight + Tokens.padding.extraSmall)

                StyledText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: root.card?.activeCodecName ?? ""
                    font: Tokens.font.label.small
                    color: Colours.palette.m3primary
                }
            }

            // Quick disconnect button
            StyledRect {
                visible: !!root.btDevice && root.btDevice.connected
                implicitWidth: Math.round(30 * Tokens.uiScale)
                implicitHeight: implicitWidth
                radius: Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                CircularIndicator {
                    anchors.centerIn: parent
                    implicitSize: Math.round(20 * Tokens.uiScale)
                    strokeWidth: Math.max(2, Math.round(2.2 * Tokens.uiScale))
                    bgColour: "transparent"
                    fgColour: Colours.palette.m3primary
                    running: root.deviceBusy
                }

                StateLayer {
                    radius: parent.radius
                    color: Colours.palette.m3onSurface
                    disabled: root.deviceBusy
                    onClicked: {
                        if (root.btDevice)
                            BluetoothAudio.disconnectDevice(root.btDevice);
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "link_off"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3onSurface
                    opacity: root.deviceBusy ? 0 : 1
                }
            }
        }

        // One-click switch to use this headset as active output if PipeWire didn't switch automatically
        IconTextButton {
            visible: !!root.card && !root.isActiveOut
            Layout.fillWidth: true
            inactiveColour: Colours.palette.m3secondaryContainer
            inactiveOnColour: Colours.palette.m3onSecondaryContainer
            verticalPadding: Tokens.padding.extraSmall
            text: Tr.tr("Use as audio output")
            icon: "volume_up"
            onClicked: {
                if (root.card)
                    BluetoothAudio.useCardAsOutput(root.card);
            }
        }

        // Divider
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Qt.alpha(Colours.palette.m3outline, 0.2)
        }

        // Empty state if no bluetooth card
        ColumnLayout {
            visible: !root.card
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.small

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "headset_off"
                fontStyle: Tokens.font.icon.large
                color: Colours.palette.m3onSurfaceVariant
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("No Bluetooth headphones connected")
                font: Tokens.font.body.medium
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        // Codec section title
        StyledText {
            visible: !!root.card
            Layout.fillWidth: true
            text: Tr.tr("Select Audio Codec")
            font: Tokens.font.label.medium
            color: Colours.palette.m3onSurfaceVariant
            elide: Text.ElideRight
        }

        // Scrollable codec profile list (clamped to screen height so top/bottom never clip)
        Flickable {
            id: codecFlickable

            visible: !!root.card
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(profileCol.implicitHeight, root.maxListHeight)

            clip: true
            contentWidth: width
            contentHeight: profileCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            ScrollBar.vertical: StyledScrollBar {
                flickable: codecFlickable
                policy: codecFlickable.contentHeight > codecFlickable.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            }

            ColumnLayout {
                id: profileCol

                width: codecFlickable.width - (codecFlickable.contentHeight > codecFlickable.height ? Tokens.padding.small : 0)
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: root.card ? root.card.profiles : []

                    StyledRect {
                        id: profileItem

                        required property var modelData

                        readonly property bool isActive: root.card?.activeProfile === modelData.id
                        readonly property bool isSwitching: BluetoothAudio.switchingCardName === (root.card?.name ?? "") && BluetoothAudio.switchingProfileId === modelData.id
                        readonly property bool isHfp: modelData.isHeadset

                        Layout.fillWidth: true
                        implicitHeight: Math.max(Math.round(44 * Tokens.uiScale), profileRow.implicitHeight + Tokens.padding.small * 2)
                        radius: Tokens.rounding.medium
                        color: isActive ? Qt.alpha(Colours.palette.m3primary, 0.12) : "transparent"
                        border.color: isActive ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3outline, 0.18)
                        border.width: isActive ? 1.5 : 1

                        StateLayer {
                            radius: parent.radius
                            disabled: BluetoothAudio.switchingProfileId.length > 0
                            onClicked: {
                                if (root.card)
                                    BluetoothAudio.setProfile(root.card.name, profileItem.modelData.id);
                            }
                        }

                        RowLayout {
                            id: profileRow

                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: Tokens.padding.medium
                            anchors.rightMargin: Tokens.padding.medium
                            spacing: Tokens.spacing.small

                            Item {
                                implicitWidth: Math.round(20 * Tokens.uiScale)
                                implicitHeight: implicitWidth

                                CircularIndicator {
                                    anchors.centerIn: parent
                                    implicitSize: Math.round(18 * Tokens.uiScale)
                                    strokeWidth: Math.max(2, Math.round(2 * Tokens.uiScale))
                                    bgColour: "transparent"
                                    fgColour: Colours.palette.m3primary
                                    running: profileItem.isSwitching
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    text: profileItem.isActive ? "radio_button_checked" : "radio_button_unchecked"
                                    color: profileItem.isActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                    fontStyle: Tokens.font.icon.small
                                    opacity: profileItem.isSwitching ? 0 : 1
                                    animate: true
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: profileItem.modelData.codec
                                    font: profileItem.isActive ? Tokens.font.body.builders.small.weight(Font.Bold).build() : Tokens.font.body.small
                                    color: profileItem.isActive ? Colours.palette.m3primary : Colours.palette.m3onSurface
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: profileItem.modelData.mode
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3onSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            MaterialIcon {
                                visible: profileItem.isHfp
                                text: "mic"
                                color: Colours.palette.m3onSurfaceVariant
                                fontStyle: Tokens.font.icon.small
                            }

                            StyledRect {
                                visible: profileItem.isActive
                                radius: Tokens.rounding.small
                                color: Colours.palette.m3primary
                                implicitWidth: activeLabel.implicitWidth + Tokens.padding.small * 1.5
                                implicitHeight: Math.max(Math.round(20 * Tokens.uiScale), activeLabel.implicitHeight + 2)

                                StyledText {
                                    id: activeLabel
                                    anchors.centerIn: parent
                                    text: Tr.tr("Active")
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3onPrimary
                                }
                            }
                        }

                        Behavior on border.color {
                            CAnim {}
                        }

                        Behavior on color {
                            CAnim {}
                        }
                    }
                }
            }
        }

        // Footer action buttons
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.extraSmall
            spacing: Tokens.spacing.small

            IconTextButton {
                Layout.fillWidth: true
                inactiveColour: Colours.palette.m3surfaceContainerHigh
                inactiveOnColour: Colours.palette.m3onSurface
                verticalPadding: Tokens.padding.extraSmall
                text: Tr.tr("Bluetooth")
                icon: "bluetooth"
                onClicked: root.popouts.currentName = "bluetooth"
            }

            IconTextButton {
                Layout.fillWidth: true
                inactiveColour: Colours.palette.m3surfaceContainerHigh
                inactiveOnColour: Colours.palette.m3onSurface
                verticalPadding: Tokens.padding.extraSmall
                text: Tr.tr("Audio")
                icon: "tune"
                onClicked: root.popouts.currentName = "audio"
            }
        }
    }
}
