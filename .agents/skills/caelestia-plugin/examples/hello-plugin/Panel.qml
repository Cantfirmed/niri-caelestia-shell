pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    property var plugin
    property var service
    property var screenState
    property bool isOpen: false
    property real availableWidth: 1280
    property real availableHeight: 800

    width: Math.min(Math.round(440 * Tokens.uiScale), Math.max(Math.round(300 * Tokens.uiScale), availableWidth - Math.round(64 * Tokens.uiScale)))
    height: Math.min(cardLayout.implicitHeight + Tokens.padding.largeIncreased * 2, Math.max(Math.round(220 * Tokens.uiScale), availableHeight - Math.round(64 * Tokens.uiScale)))

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.extraLarge
        color: Colours.palette.m3surfaceContainer
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        ColumnLayout {
            id: cardLayout

            anchors.fill: parent
            anchors.margins: Tokens.padding.largeIncreased
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: root.plugin?.icon || "waving_hand"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.medium
                    fill: 1
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: root.plugin?.name || "Hello Plugin"
                        font: Tokens.font.title.medium
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: `v${root.plugin?.version || "1.0.0"} · Esc to close`
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                        elide: Text.ElideRight
                    }
                }

                IconButton {
                    icon: "close"
                    type: IconButton.Tonal
                    isRound: true
                    onClicked: {
                        if (root.plugin)
                            root.plugin.close();
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: counterRow.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.large
                color: Colours.palette.m3surfaceContainerHigh

                RowLayout {
                    id: counterRow

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: `Clicks: ${root.service ? root.service.clickCount : 0}`
                        font: Tokens.font.body.medium
                    }

                    TextButton {
                        text: "+1"
                        type: TextButton.Filled
                        onClicked: {
                            if (root.service)
                                root.service.increment(1);
                        }
                    }

                    IconButton {
                        icon: "restart_alt"
                        type: IconButton.Tonal
                        isRound: true
                        onClicked: {
                            if (root.service)
                                root.service.reset();
                        }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.plugin ? `Plugin dir: ${root.plugin.dir}` : ""
                color: Colours.palette.m3outline
                font: Tokens.font.mono.small
                wrapMode: Text.WrapAnywhere
            }
        }
    }
}
