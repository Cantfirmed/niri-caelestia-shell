pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Calendars")

    readonly property list<string> colours: ["#78a9ff", "#62d5ac", "#ffa56f", "#c69bff", "#ff869b", "#f2ce67", "#69cedf"]
    readonly property string nextColour: colours.find(c => !Calendars.sources.some(s => s.color === c)) ?? colours[Calendars.sources.length % colours.length]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Note {
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.small
            font: Tokens.font.body.small
            text: Tr.tr("Choose which calendars appear in your sidebar and dashboard. Events are read-only.")
        }

        Repeater {
            // Keep each editor attached to its calendar across background refreshes.
            model: ScriptModel {
                values: Calendars.sources.map(s => s.id)
            }

            Card {
                id: entry

                required property int index
                required property string modelData
                readonly property var calendar: Calendars.sources[index]
                property bool editing: false

                first: index === 0
                last: index === Calendars.sources.length - 1

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    StyledRect {
                        implicitWidth: implicitHeight
                        implicitHeight: Tokens.font.body.medium.pointSize
                        radius: Tokens.rounding.full
                        color: entry.calendar.color
                        opacity: entry.calendar.enabled ? 1 : 0.4
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: entry.calendar.name
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        Note {
                            text: {
                                const c = entry.calendar;
                                const kind = c.local ? Tr.tr("Local file") : Tr.tr("Subscription");
                                const status = c.updated ? Tr.tr("Updated %1").arg(new Date(c.updated).toLocaleString(Qt.locale(), Locale.ShortFormat)) : Tr.tr("Not yet updated");
                                return Tr.tr("%1 · %2").arg(kind).arg(status);
                            }
                        }

                        Note {
                            visible: !!entry.calendar.error
                            color: Colours.palette.m3error
                            text: entry.calendar.error ? Calendars.message(entry.calendar.error) : ""
                        }
                    }

                    StyledSwitch {
                        cLayer: 2
                        checked: entry.calendar.enabled
                        disabled: Calendars.busy
                        Accessible.name: Tr.tr("Show %1").arg(entry.calendar.name)
                        onToggled: Calendars.request({ action: "update", id: entry.modelData, enabled: checked })
                    }

                    IconButton {
                        icon: "refresh"
                        type: IconButton.Text
                        disabled: Calendars.busy
                        Accessible.name: Tr.tr("Refresh calendar")
                        onClicked: Calendars.request({ action: "refresh", id: entry.modelData })
                    }

                    IconButton {
                        icon: entry.editing ? "expand_less" : "edit"
                        type: IconButton.Text
                        Accessible.name: entry.editing ? Tr.tr("Close editor") : Tr.tr("Edit calendar")
                        onClicked: entry.editing = !entry.editing
                    }
                }

                Loader {
                    Layout.fillWidth: true
                    visible: active
                    active: entry.editing

                    sourceComponent: ColumnLayout {
                        id: editor

                        property bool confirming: false
                        spacing: Tokens.spacing.medium

                        Note {
                            visible: entry.calendar.local && !editor.confirming
                            text: entry.calendar.path ?? ""
                        }

                        CalendarFields {
                            id: editFields

                            visible: !editor.confirming
                            Component.onCompleted: {
                                name = entry.calendar.name;
                                colour = entry.calendar.color;
                            }
                            onAccepted: {
                                if (!save.disabled)
                                    save.clicked();
                            }
                        }

                        Note {
                            visible: editor.confirming
                            font: Tokens.font.body.small
                            text: Tr.tr("Remove “%1” from this device? The original calendar won’t change.").arg(entry.calendar.name)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            IconTextButton {
                                visible: !editor.confirming
                                type: IconTextButton.Text
                                icon: "delete"
                                text: Tr.tr("Remove")
                                inactiveOnColour: Colours.palette.m3error
                                onClicked: editor.confirming = true
                            }

                            Item { Layout.fillWidth: true }

                            TextButton {
                                type: TextButton.Text
                                text: Tr.tr("Cancel")
                                onClicked: {
                                    if (editor.confirming)
                                        editor.confirming = false;
                                    else
                                        entry.editing = false;
                                }
                            }

                            TextButton {
                                id: save

                                visible: !editor.confirming
                                text: Tr.tr("Save")
                                disabled: Calendars.busy || !editFields.name.trim()
                                onClicked: {
                                    Calendars.request({ action: "update", id: entry.modelData, name: editFields.name.trim(), color: editFields.colour });
                                    entry.editing = false;
                                }
                            }

                            TextButton {
                                visible: editor.confirming
                                text: Tr.tr("Remove calendar")
                                inactiveColour: Colours.palette.m3error
                                inactiveOnColour: Colours.palette.m3onError
                                disabled: Calendars.busy
                                onClicked: Calendars.request({ action: "remove", id: entry.modelData })
                            }
                        }
                    }
                }
            }
        }

        SectionHeader {
            first: Calendars.sources.length === 0
            text: Tr.tr("Add a calendar")
        }

        Card {
            id: form

            property string path: ""
            property bool submitting: false
            first: true

            Connections {
                target: Calendars

                function onAdded(): void {
                    if (!form.submitting)
                        return;
                    form.path = "";
                    link.clear();
                    addFields.name = "";
                    addFields.colour = "";
                    help.open = false;
                }

                function onBusyChanged(): void {
                    if (!Calendars.busy)
                        form.submitting = false;
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: width >= Math.max(subscribe.implicitWidth, choose.implicitWidth) * 2 + columnSpacing ? 2 : 1
                rowSpacing: Tokens.spacing.small
                columnSpacing: Tokens.spacing.small

                IconTextButton {
                    id: subscribe

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    isRound: true
                    icon: "link"
                    text: Tr.tr("Subscribe with link")
                    type: form.path ? IconTextButton.Tonal : IconTextButton.Filled
                    disabled: form.submitting
                    onClicked: {
                        form.path = "";
                        link.forceActiveFocus();
                    }
                }

                IconTextButton {
                    id: choose

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    isRound: true
                    icon: "folder_open"
                    text: Tr.tr("Choose .ics file")
                    type: form.path ? IconTextButton.Filled : IconTextButton.Tonal
                    disabled: form.submitting
                    onClicked: picker.open()

                    FileDialog {
                        id: picker

                        title: Tr.tr("Choose a calendar")
                        filterLabel: Tr.tr("Calendar files")
                        filters: ["ics"]
                        onAccepted: path => {
                            link.clear();
                            link.isError = false;
                            form.path = path;
                        }
                    }
                }
            }

            StyledTextField {
                id: link

                Layout.fillWidth: true
                Layout.preferredWidth: 0
                visible: !form.path
                readOnly: form.submitting
                placeholderText: Tr.tr("Paste an https:// or webcal:// link")
                echoMode: TextInput.Password
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                validate: value => /^(https|webcal):\/\/[^\s/?#][^\s]*$/i.test(value.trim())
                onAccepted: {
                    if (!add.disabled)
                        add.clicked();
                }
            }

            Note {
                visible: !!form.path
                font: Tokens.font.body.small
                text: form.path
            }

            Note {
                color: link.isError && !form.path ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                text: form.path ? Tr.tr("Events reload when this file changes.") : link.isError ? Tr.tr("Use a subscription link starting with https:// or webcal://.") : Tr.tr("Refreshes every 15 minutes. Keep this link private — it can give access to your events.")
            }

            CalendarFields {
                id: addFields

                optional: true
                enabled: !form.submitting
                onAccepted: {
                    if (!add.disabled)
                        add.clicked();
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                Note {
                    text: Calendars.busy ? Tr.tr("Updating calendars…") : Calendars.error
                    color: Calendars.busy ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3error
                }

                IconTextButton {
                    id: add

                    isRound: true
                    icon: "add"
                    text: Tr.tr("Add calendar")
                    disabled: Calendars.busy || (!form.path && (!link.text.trim() || !link.valid))
                    onClicked: {
                        form.submitting = true;
                        Calendars.request({ action: "add", source: form.path || link.text.trim(), name: addFields.name.trim(), color: addFields.selectedColour });
                    }
                }
            }
        }

        RowButton {
            id: help

            property bool open: false
            last: !open
            icon: "help"
            text: Tr.tr("Where do I find my calendar link?")
            trailingIcon: open ? "expand_less" : "expand_more"
            onClicked: open = !open
        }

        Card {
            visible: help.open
            last: true

            Note {
                text: Tr.tr("Google Calendar: Open Settings, select the calendar, then Integrate calendar. Copy the secret address in iCal format.")
            }
            Note {
                text: Tr.tr("Outlook on the web: Go to Settings → Calendar → Shared calendars. Under Publish a calendar, copy the ICS link.")
            }
            Note {
                text: Tr.tr("Apple Calendar: On iCloud.com, open the calendar’s sharing options. Copy the link under Public Calendar.")
            }
            Note {
                text: Tr.tr("Nextcloud: Open the shared calendar and copy its subscription link, not the CalDAV address. For a private calendar, use the calendar menu to download an .ics file.")
            }
            Note {
                font: Tokens.font.body.small
                text: Tr.tr("Publishing can let anyone with the link read your events. To keep a calendar private, export an .ics file instead.")
            }
        }

        SectionHeader {
            text: Tr.tr("Notifications and sidebar")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Event reminders")
            subtext: Tr.tr("Notify me 10 minutes before timed events")
            checked: Calendars.reminders
            disabled: Calendars.busy
            onToggled: Calendars.request({ action: "settings", reminders: checked })
        }

        ToggleRow {
            last: !Calendars.indicator
            text: Tr.tr("Next event")
            subtext: Tr.tr("Show the next event under the sidebar clock")
            checked: Calendars.indicator
            disabled: Calendars.busy
            onToggled: Calendars.request({ action: "settings", indicator: checked })
        }

        ToggleRow {
            visible: Calendars.indicator
            last: true
            text: Tr.tr("Show future dates")
            subtext: Tr.tr("Turn off to show only today’s next event time")
            checked: Calendars.futureDates
            disabled: Calendars.busy
            onToggled: Calendars.request({ action: "settings", futureDates: checked })
        }
    }

    component Card: ConnectedRect {
        default property alias rows: body.data

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + body.anchors.margins * 2

        ColumnLayout {
            id: body

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium
        }
    }

    component Note: StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font: Tokens.font.label.small
        color: Colours.palette.m3onSurfaceVariant
    }

    component CalendarFields: GridLayout {
        id: fields

        property alias name: nameField.text
        property bool optional: false
        property string colour: ""
        readonly property string selectedColour: colour || root.nextColour
        signal accepted

        Layout.fillWidth: true
        columns: width >= swatches.implicitWidth + columnSpacing + Tokens.font.body.small.pointSize * 16 ? 2 : 1
        rowSpacing: Tokens.spacing.medium
        columnSpacing: Tokens.spacing.large

        StyledTextField {
            id: nameField

            Layout.fillWidth: true
            Layout.preferredWidth: 0
            placeholderText: fields.optional ? Tr.tr("Name (optional)") : Tr.tr("Calendar name")
            maximumLength: 80
            onAccepted: fields.accepted()
        }

        RowLayout {
            id: swatches

            spacing: Tokens.spacing.small

            Repeater {
                model: root.colours

                IconButton {
                    required property string modelData

                    icon: "check"
                    isRound: true
                    font: Tokens.font.icon.small
                    inactiveColour: modelData
                    inactiveOnColour: "#16232e"
                    label.opacity: fields.selectedColour === modelData ? 1 : 0
                    Accessible.name: Tr.tr("Calendar colour %1").arg(modelData)
                    onClicked: fields.colour = modelData
                }
            }
        }
    }
}
