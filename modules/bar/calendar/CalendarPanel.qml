pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services

Item {
    id: root

    required property var visibilities
    property date currentDate: new Date()
    readonly property int currMonth: currentDate.getMonth()
    readonly property int currYear: currentDate.getFullYear()
    onShouldBeActiveChanged: {
        if (shouldBeActive) {
            currentDate = new Date();
            Calendars.views = [...Calendars.views, root];
        } else {
            Calendars.views = Calendars.views.filter(view => view !== root);
        }
    }
    Component.onDestruction: Calendars.views = Calendars.views.filter(view => view !== root)

    readonly property bool shouldBeActive: visibilities?.calendar ?? false
    property real offsetScale: shouldBeActive ? 0 : 1
    clip: true
    visible: offsetScale < 1
    anchors.leftMargin: (-implicitWidth - 5) * offsetScale
    implicitWidth: Math.min(parent.width, Math.round(366 * Tokens.uiScale))
    implicitHeight: Math.min(parent.height, Math.round((Calendars.sources.length ? 584 : 452) * Tokens.uiScale))
    width: implicitWidth
    height: implicitHeight

    opacity: 1 - offsetScale


    Behavior on offsetScale {
        Anim {}
    }

    Loader {
        id: content

        anchors.fill: parent

        active: root.shouldBeActive || root.visible

        sourceComponent: StyledRect {
            id: bg

            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.extraLarge

            ColumnLayout {
                id: calLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    IconButton {
                        icon: "chevron_left"
                        type: IconButton.Text
                        font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                        padding: Tokens.padding.small
                        onClicked: root.currentDate = new Date(root.currYear, root.currMonth - 1, 1)
                    }

                    Item {
                        Layout.fillWidth: true

                        implicitWidth: monthYearDisplay.implicitWidth + Tokens.padding.large * 2
                        implicitHeight: monthYearDisplay.implicitHeight + Tokens.padding.extraSmall * 2

                        StateLayer {
                            color: Colours.palette.m3primary
                            radius: pressed ? Tokens.rounding.small : Tokens.rounding.large
                            onClicked: root.currentDate = new Date()

                            Behavior on radius {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }
                        }

                        StyledText {
                            id: monthYearDisplay

                            anchors.centerIn: parent
                            text: grid.title
                            color: Colours.palette.m3primary
                            font: Tokens.font.title.builders.small.capitalisation(Font.Capitalize).build()
                        }
                    }

                    IconButton {
                        icon: "chevron_right"
                        type: IconButton.Text
                        font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                        padding: Tokens.padding.small
                        onClicked: root.currentDate = new Date(root.currYear, root.currMonth + 1, 1)
                    }
                }

                DayOfWeekRow {
                    id: daysRow

                    Layout.fillWidth: true
                    locale: grid.locale

                    delegate: StyledText {
                        required property var model

                        horizontalAlignment: Text.AlignHCenter
                        text: model.shortName
                        font: Tokens.font.body.builders.small.weight(Font.Medium).build()
                        color: (model.day === 0 || model.day === 6) ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
                    }
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: grid.implicitHeight

                    MonthGrid {
                        id: grid

                        month: root.currMonth
                        year: root.currYear

                        anchors.fill: parent

                        spacing: Math.max(1, Math.round(3 * Tokens.uiScale))
                        locale: Qt.locale()

                        delegate: CalendarDay {
                            month: grid.month
                            selected: model.date.toDateString() === root.currentDate.toDateString()
                            onPicked: day => root.currentDate = day
                        }
                    }
                }

                StyledRect {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Colours.palette.m3outlineVariant
                }

                CalendarAgenda {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.round(200 * root.Tokens.uiScale)
                    day: root.currentDate
                    onConfigure: {
                        if (root.visibilities)
                            root.visibilities.calendar = false;
                        WindowFactory.create(null, { currentPageIdx: PageRegistry.calendarsIndex });
                    }
                }
            }
        }
    }

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
