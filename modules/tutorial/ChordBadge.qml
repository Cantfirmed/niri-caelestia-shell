pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Row {
    id: root

    property var chord: null
    property bool compact: false
    property bool emphasized: false

    readonly property real keyHeight: Math.round((compact ? 26 : 34) * Tokens.uiScale)
    readonly property real gap: Tokens.spacing.extraSmall

    spacing: root.gap

    Repeater {
        model: root.chord?.display ?? []

        Item {
            id: part

            required property var modelData
            required property int index

            readonly property bool showPlus: part.index < (root.chord?.display?.length ?? 0) - 1

            implicitWidth: keyBox.implicitWidth + (part.showPlus ? root.gap + plusLabel.implicitWidth : 0)
            implicitHeight: keyBox.implicitHeight

            Rectangle {
                id: keyBox

                readonly property bool isModifier: part.modelData.kind === "modifier"
                readonly property color fillColour: {
                    if (root.emphasized)
                        return Qt.rgba(Colours.palette.m3primary.r, Colours.palette.m3primary.g, Colours.palette.m3primary.b, isModifier ? 0.32 : 0.2);
                    return Qt.rgba(Colours.palette.m3surfaceContainerHigh.r, Colours.palette.m3surfaceContainerHigh.g, Colours.palette.m3surfaceContainerHigh.b, 0.85);
                }

                implicitWidth: Math.max(root.keyHeight, keyText.implicitWidth + Tokens.padding.small * 2)
                implicitHeight: root.keyHeight
                radius: Tokens.rounding.small
                color: fillColour
                border.width: root.emphasized ? 1.5 : 1
                border.color: root.emphasized
                    ? Colours.palette.m3primary
                    : Colours.palette.m3outlineVariant

                StyledText {
                    id: keyText

                    anchors.centerIn: parent
                    text: part.modelData.label ?? ""
                    color: root.emphasized ? Colours.on(keyBox.fillColour) : Colours.palette.m3onSurface
                    font: {
                        if (root.compact)
                            return Tokens.font.mono.builders.small.weight(Font.DemiBold).build();
                        return Tokens.font.mono.builders.medium.weight(root.emphasized ? Font.Bold : Font.DemiBold).build();
                    }
                }
            }

            StyledText {
                id: plusLabel

                anchors.left: keyBox.right
                anchors.leftMargin: root.gap
                anchors.verticalCenter: keyBox.verticalCenter
                visible: part.showPlus
                text: "+"
                color: Colours.palette.m3outline
                font: Tokens.font.mono.builders.small.weight(Font.Bold).build()
            }
        }
    }
}
