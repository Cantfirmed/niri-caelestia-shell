pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    property var keyboard: null
    property var requiredKeyIds: ({})
    property var pressedKeyIds: ({})
    property var errorKeyIds: ({})

    readonly property var keys: keyboard?.keys ?? []
    readonly property real layoutWidth: keyboard?.width ?? 18.2
    readonly property real layoutHeight: keyboard?.height ?? 6.7
    readonly property real unit: Math.min(width / layoutWidth, height / layoutHeight)

    Repeater {
        model: root.keys

        Rectangle {
            id: key

            required property var modelData

            readonly property string keyId: modelData.id
            readonly property bool isRequired: root.requiredKeyIds[keyId] === true
            readonly property bool isPressed: root.pressedKeyIds[keyId] === true
            readonly property bool isError: root.errorKeyIds[keyId] === true
            readonly property color fillColour: {
                if (isError)
                    return Qt.rgba(Colours.palette.m3error.r, Colours.palette.m3error.g, Colours.palette.m3error.b, 0.86);
                if (isPressed)
                    return Qt.rgba(Colours.palette.m3success.r, Colours.palette.m3success.g, Colours.palette.m3success.b, 0.86);
                if (isRequired)
                    return Qt.rgba(Colours.palette.m3primary.r, Colours.palette.m3primary.g, Colours.palette.m3primary.b, 0.74);
                return Qt.rgba(Colours.palette.m3surfaceContainerHigh.r, Colours.palette.m3surfaceContainerHigh.g, Colours.palette.m3surfaceContainerHigh.b, 0.38);
            }
            readonly property color textColour: {
                if (isError || isPressed || isRequired)
                    return Colours.on(fillColour);
                return Colours.palette.m3onSurface;
            }
            readonly property color outlineColour: {
                if (isError)
                    return Colours.palette.m3error;
                if (isPressed)
                    return Colours.palette.m3success;
                if (isRequired)
                    return Colours.palette.m3primary;
                return Qt.rgba(Colours.palette.m3outlineVariant.r, Colours.palette.m3outlineVariant.g, Colours.palette.m3outlineVariant.b, 0.55);
            }
            readonly property bool shortLabel: {
                const len = (modelData.label ?? "").length;
                return modelData.modifier || len > 2;
            }

            x: modelData.x * root.unit
            y: modelData.y * root.unit
            width: modelData.w * root.unit
            height: modelData.h * root.unit
            radius: Math.max(3, Math.round(Math.min(width, height) * 0.18))
            color: fillColour
            border.width: (isRequired || isPressed || isError) ? 2 : Math.max(1, Math.round(root.unit * 0.022))
            border.color: outlineColour

            StyledText {
                anchors.centerIn: parent
                width: parent.width - Tokens.padding.extraSmall
                text: key.modelData.label ?? ""
                color: key.textColour
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                font.family: Tokens.font.mono.medium.family
                font.weight: Font.DemiBold
                font.pixelSize: Math.max(7, Math.round(root.unit * (key.shortLabel ? 0.165 : 0.23)))
                renderType: Text.NativeRendering
            }

            StyledText {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: Math.max(1, Math.round(root.unit * 0.05))
                anchors.rightMargin: Math.max(2, Math.round(root.unit * 0.07))
                visible: (key.modelData.shift ?? "") !== ""
                text: key.modelData.shift ?? ""
                color: key.textColour
                opacity: 0.78
                font.family: Tokens.font.mono.medium.family
                font.weight: Font.Medium
                font.pixelSize: Math.max(6, Math.round(root.unit * 0.13))
                renderType: Text.NativeRendering
            }

            StyledText {
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.bottomMargin: Math.max(1, Math.round(root.unit * 0.05))
                anchors.rightMargin: Math.max(2, Math.round(root.unit * 0.07))
                visible: (key.modelData.alt ?? "") !== ""
                text: key.modelData.alt ?? ""
                color: key.textColour
                opacity: 0.72
                font.family: Tokens.font.mono.medium.family
                font.weight: Font.Medium
                font.pixelSize: Math.max(6, Math.round(root.unit * 0.135))
                renderType: Text.NativeRendering
            }
        }
    }
}
