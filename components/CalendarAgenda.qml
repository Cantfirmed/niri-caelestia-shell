pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    required property date day
    property bool showBack: false
    signal back()
    signal configure()
    readonly property var daily: Calendars.forDay(day)
    readonly property bool upcoming: !daily.length && Qt.formatDate(day, "yyyy-MM-dd") === Calendars.today
    readonly property var entries: upcoming ? Calendars.events.filter(e => e.start > Date.now()).slice(0, 5) : daily
    property string expanded: ""
    onDayChanged: expanded = ""
    spacing: Tokens.spacing.small

    function label(event: var): string {
        const start = new Date(event.start);
        const last = new Date(Math.max(event.start, event.end - 1));
        const spans = start.toDateString() !== last.toDateString();
        const prefix = upcoming || spans ? Qt.formatDate(start, "ddd d MMM") + " · " : "";
        if (event.allDay)
            return spans ? Qt.formatDate(start, "d MMM") + " – " + Qt.formatDate(last, "d MMM") + " · " + Tr.tr("All day") : prefix + Tr.tr("All day");
        const end = event.end > event.start ? " – " + (spans ? Qt.formatDate(new Date(event.end), "d MMM ") : "") + Calendars.timeLabel(event.end) : "";
        return prefix + Calendars.timeLabel(event.start) + end;
    }

    RowLayout {
        Layout.fillWidth: true
        IconButton {
            visible: root.showBack
            icon: "arrow_back"
            type: IconButton.Text
            padding: Tokens.padding.small
            onClicked: root.back()
        }
        StyledText {
            Layout.fillWidth: true
            text: root.upcoming && root.entries.length ? Tr.tr("Upcoming") : Qt.formatDate(root.day, "dddd, d MMMM")
            font: Tokens.font.title.small
            elide: Text.ElideRight
        }
        IconButton {
            icon: "settings"
            type: IconButton.Text
            padding: Tokens.padding.small
            onClicked: root.configure()
        }
    }

    TextButton {
        Layout.alignment: Qt.AlignHCenter
        visible: !Calendars.sources.length
        text: Tr.tr("Add a calendar")
        onClicked: root.configure()
    }
    StyledText {
        visible: !!Calendars.sources.length && !root.entries.length
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: Calendars.busy ? Tr.tr("Loading events…") : root.upcoming ? Tr.tr("No upcoming events") : Tr.tr("No events")
        color: Colours.palette.m3onSurfaceVariant
    }
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Tokens.spacing.small
        model: root.entries
        reuseItems: true
        delegate: StyledRect {
            id: card
            required property var modelData
            required property int index
            readonly property bool open: root.expanded === modelData.id
            width: list.width
            implicitHeight: details.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.medium
            color: Qt.alpha(modelData.calendar.color, 0.1)

            StateLayer {
                radius: card.radius
                onClicked: {
                    root.expanded = card.open ? "" : card.modelData.id;
                    if (card.open)
                        Qt.callLater(() => list.positionViewAtIndex(card.index, ListView.Beginning));
                }
            }
            StyledRect {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height - Tokens.padding.medium * 2
                width: Math.round(4 * Tokens.uiScale)
                radius: width / 2
                color: card.modelData.calendar.color
            }
            ColumnLayout {
                id: details
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                anchors.topMargin: Tokens.padding.small
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        Layout.fillWidth: true
                        text: card.modelData.title || Tr.tr("Untitled event")
                        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                        elide: Text.ElideRight
                        wrapMode: card.open ? Text.Wrap : Text.NoWrap
                    }
                    MaterialIcon {
                        text: card.open ? "expand_less" : "expand_more"
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.label(card.modelData) + " · " + card.modelData.calendar.name
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: card.open && !!text
                    text: [card.modelData.location, card.modelData.description].filter(Boolean).join("\n")
                    wrapMode: Text.Wrap
                }
                TextButton {
                    visible: card.open && /^https?:\/\//i.test(card.modelData.url)
                    text: Tr.tr("Open event link")
                    type: TextButton.Text
                    onClicked: Qt.openUrlExternally(card.modelData.url)
                }
            }
        }
    }
}
