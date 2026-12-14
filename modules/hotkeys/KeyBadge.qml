pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.services

Row {
    id: root

    property var parts: []
    property string keyString: ""
    readonly property var effectiveParts: (parts && parts.length > 0) ? parts : (keyString ? keyString.split(" + ") : [])

    spacing: Tokens.spacing.extraSmall

    Repeater {
        model: root.effectiveParts

        Row {
            id: partRow

            required property string modelData
            required property int index

            spacing: Tokens.spacing.extraSmall

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(Math.round(22 * Tokens.uiScale), keyLabel.implicitHeight + Tokens.padding.extraSmall)
                width: keyLabel.implicitWidth + Tokens.padding.small * 2
                radius: Tokens.rounding.small
                color: Colours.tPalette.m3surfaceContainerHigh
                border.width: 1
                border.color: Colours.palette.m3outlineVariant

                Text {
                    id: keyLabel
                    anchors.centerIn: parent
                    text: partRow.modelData
                    font: Tokens.font.mono.builders.small.weight(Font.DemiBold).build()
                    color: Colours.palette.m3primary
                    renderType: Text.NativeRendering
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: partRow.index < root.effectiveParts.length - 1
                text: "+"
                font: Tokens.font.mono.builders.small.weight(Font.Bold).build()
                color: Colours.palette.m3outline
                renderType: Text.NativeRendering
            }
        }
    }
}
