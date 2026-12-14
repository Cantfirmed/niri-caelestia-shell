pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Plugins")
    isSubPage: false

    Component.onCompleted: PluginManager.reload()

    function formatDescription(item: var): string {
        if (!item.valid)
            return item.error || Tr.tr("Invalid manifest");
        if (item.runtimeError)
            return item.runtimeError;
        const parts = [];
        if (item.description)
            parts.push(item.description);
        if (item.version)
            parts.push(`v${item.version}`);
        if (item.shortcutHint)
            parts.push(item.shortcutHint);
        return parts.join(" · ");
    }

    function formatStatus(item: var): string {
        if (!item.valid || item.runtimeError)
            return Tr.tr("Error");
        if (!PluginManager.masterEnabled)
            return Tr.tr("Paused");
        return item.userEnabled ? Tr.tr("Enabled") : Tr.tr("Disabled");
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Plugin directory & reload card
        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: dirRow.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: dirRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "folder_open"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.medium
                    fill: 1
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Plugins directory")
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Paths.shortenHome(PluginManager.pluginsDir)
                        color: Colours.palette.m3outline
                        font: Tokens.font.mono.small
                        elide: Text.ElideMiddle
                    }
                }

                IconButton {
                    Layout.alignment: Qt.AlignVCenter
                    icon: "refresh"
                    type: IconButton.Tonal
                    isRound: true
                    disabled: PluginManager.scanning
                    onClicked: PluginManager.reload()
                }

                StyledSwitch {
                    Layout.alignment: Qt.AlignVCenter
                    cLayer: 2
                    checked: PluginManager.masterEnabled
                    onToggled: checked => {
                        if (GlobalConfig.extra)
                            GlobalConfig.extra.plugins = checked;
                    }
                }
            }
        }

        // Empty state
        ConnectedRect {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            visible: PluginManager.plugins.length === 0 && !PluginManager.scanning
            first: true
            last: true
            implicitHeight: emptyCol.implicitHeight + Tokens.padding.extraLarge * 2

            ColumnLayout {
                id: emptyCol

                anchors.centerIn: parent
                width: parent.width - Tokens.padding.largeIncreased * 2
                spacing: Tokens.spacing.small

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "extension"
                    color: Colours.palette.m3outlineVariant
                    fontStyle: Tokens.font.icon.extraLarge
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Tr.tr("No plugins installed")
                    font: Tokens.font.title.medium
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: Tr.tr("Drop a plugin folder containing manifest.json into %1 and click Reload.").arg(Paths.shortenHome(PluginManager.pluginsDir))
                    color: Colours.palette.m3outline
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Grouped plugin cards
        Repeater {
            model: PluginManager.groupedPlugins

            delegate: ColumnLayout {
                id: groupCol

                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                SectionHeader {
                    text: groupCol.modelData.category
                }

                Repeater {
                    model: groupCol.modelData.items

                    delegate: PluginRow {
                        id: pluginRow

                        required property var modelData
                        required property int index

                        first: index === 0
                        last: index === groupCol.modelData.items.length - 1

                        icon: modelData.icon || "extension"
                        title: modelData.name || modelData.id
                        description: root.formatDescription(modelData)
                        statusText: root.formatStatus(modelData)
                        hasError: !modelData.valid || !!modelData.runtimeError
                        checked: modelData.valid && modelData.userEnabled
                        disabled: !modelData.valid || !PluginManager.masterEnabled
                        actionVisible: modelData.valid && modelData.enabled && modelData.hasPanel

                        onToggled: checked => PluginManager.setEnabled(modelData.id, checked)
                        onActivated: PluginManager.open(modelData.id, null)
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Layout.leftMargin: Tokens.padding.small
            Layout.rightMargin: Tokens.padding.small
            visible: PluginManager.plugins.length > 0

            text: Tr.tr("Disabling a plugin stops its background service and closes its panel on every screen. Use 'qs -c niri-caelestia-shell ipc call plugins toggle <id>' to bind a plugin to a Niri shortcut.")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }
    }
}
