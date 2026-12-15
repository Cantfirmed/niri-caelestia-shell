pragma ComponentBehavior: Bound

import QtQuick
import M3Shapes
import Caelestia.Config
import qs.services

Item {
    id: root

    required property var model
    required property int month
    property bool selected: false
    signal picked(date day)

    readonly property var colors: [...new Set(Calendars.forDay(model.date).map(e => e.calendar.color))].slice(0, 3)
    readonly property bool today: Qt.formatDate(model.date, "yyyy-MM-dd") === Calendars.today
    implicitWidth: implicitHeight
    implicitHeight: number.implicitHeight + Tokens.padding.small + Math.round(6 * Tokens.uiScale)
    opacity: today || model.month === month ? 1 : 0.4

    StateLayer {
        radius: height / 2
        onClicked: root.picked(root.model.date)
    }

    StyledRect {
        anchors.centerIn: number
        width: Math.min(root.width, number.implicitHeight + Tokens.padding.small)
        height: width
        radius: width / 2
        visible: root.selected && !root.today
        color: Colours.palette.m3secondaryContainer
    }

    Loader {
        anchors.centerIn: number
        active: root.today
        sourceComponent: MaterialShape {
            implicitSize: Math.min(root.width, number.implicitHeight + root.Tokens.padding.small)
            shape: MaterialShape.Sunny
            color: Colours.palette.m3primary
        }
    }

    StyledText {
        id: number
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -Math.round(3 * Tokens.uiScale)
        text: Qt.locale().toString(root.model.day)
        color: root.today ? Colours.palette.m3onPrimary : root.selected ? Colours.palette.m3onSecondaryContainer : [0, 6].includes(root.model.date.getDay()) ? Colours.palette.m3tertiary : Colours.palette.m3onSurfaceVariant
        font: Tokens.font.body.small
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        spacing: Math.max(1, Math.round(2 * Tokens.uiScale))
        Repeater {
            model: root.colors
            delegate: StyledRect {
                required property string modelData
                implicitWidth: Math.max(3, Math.round(5 * Tokens.uiScale))
                implicitHeight: implicitWidth
                radius: width / 2
                color: modelData
            }
        }
    }
}
