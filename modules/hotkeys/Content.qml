pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Rectangle {
    id: root

    required property PersistentProperties visibilities
    property real availableWidth: 0
    property real availableHeight: 0

    property string searchQuery: ""
    property string activeCategory: "all"

    readonly property var categories: [
        { id: "all", title: qsTr("All"), icon: "apps" },
        { id: "window", title: qsTr("Window Actions"), icon: "web_asset" },
        { id: "nav", title: qsTr("Navigation & Movement"), icon: "open_with" },
        { id: "layout", title: qsTr("Layout & Sizing"), icon: "view_column" },
        { id: "workspaces", title: qsTr("Workspaces & Overview"), icon: "grid_view" },
        { id: "shell", title: qsTr("Caelestia Shell"), icon: "widgets" },
        { id: "apps", title: qsTr("Apps & Launchers"), icon: "rocket_launch" },
        { id: "tools", title: qsTr("Screenshots & Tools"), icon: "crop" }
    ]

    readonly property var indexedShortcuts: {
        const raw = [
            // --- Window Actions ---
            { category: "window", keys: "Mod + Q", desc: qsTr("Close focused window") },
            { category: "window", keys: "Mod + F", desc: qsTr("Maximize column (toggle)") },
            { category: "window", keys: "Mod + Shift + F", desc: qsTr("Toggle windowed fullscreen") },
            { category: "window", keys: "Mod + Shift + G", desc: qsTr("Fullscreen window") },
            { category: "window", keys: "Mod + Alt + F", desc: qsTr("Maximize window to screen edges") },
            { category: "window", keys: "Mod + Alt + Space", desc: qsTr("Toggle window floating mode") },
            { category: "window", keys: "Mod + Shift + V", desc: qsTr("Switch focus between floating and tiling") },
            { category: "window", keys: "Mod + Alt + M", desc: qsTr("Mute focused window audio") },

            // --- Navigation & Movement ---
            { category: "nav", keys: "Mod + H / →", desc: qsTr("Focus column left / right (arrows also work)") },
            { category: "nav", keys: "Mod + J / K", desc: qsTr("Focus window down / up in column (or Mod + ↓ / ↑)") },
            { category: "nav", keys: "Mod + Shift + H / L", desc: qsTr("Move focused column left / right") },
            { category: "nav", keys: "Mod + Shift + J / K", desc: qsTr("Move focused window down / up in column") },
            { category: "nav", keys: "Mod + Ctrl + ← / →", desc: qsTr("Stack into / expel from column (also Mod + [ / ])") },
            { category: "nav", keys: "Mod + .", desc: qsTr("Expel window from column into new column") },
            { category: "nav", keys: "Alt + Tab", desc: qsTr("Switch to next recent window (MRU)") },
            { category: "nav", keys: "Alt + Shift + Tab", desc: qsTr("Switch to previous recent window") },

            // --- Layout & Sizing ---
            { category: "layout", keys: "Mod + R", desc: qsTr("Cycle preset column width (33%, 50%, 66%, 80%, 100%)") },
            { category: "layout", keys: "Mod + - / =", desc: qsTr("Adjust column width by -5% / +5%") },
            { category: "layout", keys: "Mod + Alt + R", desc: qsTr("Cycle preset window height") },
            { category: "layout", keys: "Mod + Shift + - / =", desc: qsTr("Adjust window height by -5% / +5%") },
            { category: "layout", keys: "Mod + Ctrl + R", desc: qsTr("Reset window height to default") },
            { category: "layout", keys: "Mod + Ctrl + F", desc: qsTr("Expand column to available screen width") },
            { category: "layout", keys: "Mod + C", desc: qsTr("Center focused column on screen") },
            { category: "layout", keys: "Mod + Ctrl + C", desc: qsTr("Center all visible columns on screen") },

            // --- Workspaces & Overview ---
            { category: "workspaces", keys: "Mod + 1 .. 9", desc: qsTr("Switch to workspace 1 through 9") },
            { category: "workspaces", keys: "Mod + Shift + 1 .. 9", desc: qsTr("Move focused column to workspace 1..9") },
            { category: "workspaces", keys: "Mod + Alt + 1 .. 9", desc: qsTr("Move column to workspace 1..9 (silent)") },
            { category: "workspaces", keys: "Mod + Ctrl + U / I", desc: qsTr("Move window down / up & switch workspace") },
            { category: "workspaces", keys: "Mod + Tab", desc: qsTr("Toggle workspace overview (also Mod + Shift + D)") },

            // --- Caelestia Shell ---
            { category: "shell", keys: "Mod + Space", desc: qsTr("Toggle application search launcher") },
            { category: "shell", keys: "Mod + D", desc: qsTr("Toggle top dashboard (weather, media, stats)") },
            { category: "shell", keys: "Mod + I", desc: qsTr("Open Nexus control panel & settings") },
            { category: "shell", keys: "Mod + N", desc: qsTr("Toggle utilities drawer (quick toggles, recorder)") },
            { category: "shell", keys: "Mod + Shift + N", desc: qsTr("Toggle notifications sidebar") },
            { category: "shell", keys: "Mod + A", desc: qsTr("Toggle sound & audio device panel") },
            { category: "shell", keys: "Mod + B", desc: qsTr("Open Biri Shader FX hotmenu") },
            { category: "shell", keys: "Mod + L", desc: qsTr("Lock the screen") },
            { category: "shell", keys: "Mod + Esc", desc: qsTr("Toggle power session menu (or Ctrl + Alt + Del)") },
            { category: "shell", keys: "Mod + Shift + E", desc: qsTr("Quit Niri compositor session") },
            { category: "shell", keys: "Mod + Ctrl + T", desc: qsTr("Open the interactive Niri & Caelestia tutorial") },

            // --- Apps & Launchers ---
            { category: "apps", keys: "Mod + Return", desc: qsTr("Launch Kitty terminal") },
            { category: "apps", keys: "Mod + Shift + Return", desc: qsTr("Launch floating Kitty terminal") },
            { category: "apps", keys: "Mod + T", desc: qsTr("Launch Kitty terminal with tmux session") },
            { category: "apps", keys: "Mod + O", desc: qsTr("Launch Firefox web browser") },
            { category: "apps", keys: "Mod + E", desc: qsTr("Launch Dolphin file manager") },
            { category: "apps", keys: "Mod + X", desc: qsTr("Launch VS Code IDE") },
            { category: "apps", keys: "Mod + V", desc: qsTr("Open clipboard manager") },
            { category: "apps", keys: "Mod + W", desc: qsTr("Open wallpaper selector") },
            { category: "apps", keys: "Mod + P", desc: qsTr("Open display output switcher") },
            { category: "apps", keys: "Ctrl + Shift + Esc", desc: qsTr("Launch Btop system monitor in Kitty") },

            // --- Screenshots & Tools ---
            { category: "tools", keys: "Print / Mod + Shift + S", desc: qsTr("Interactive screenshot tool (Area, Window, Fullscreen)") },
            { category: "tools", keys: "Alt + Print / Mod + Alt + S", desc: qsTr("Capture window screenshot") },
            { category: "tools", keys: "Ctrl + Print / Mod + Ctrl + S", desc: qsTr("Capture full screen screenshot") },
            { category: "tools", keys: "Mod + Shift + X", desc: qsTr("Region OCR (extract text from screen)") },
            { category: "tools", keys: "Mod + Shift + A", desc: qsTr("Region search (reverse image search)") }
        ];

        return raw.map(item => ({
            category: item.category,
            keys: item.keys,
            parts: item.keys.split(" + "),
            desc: item.desc,
            haystack: (item.keys + " " + item.desc).toLowerCase()
        }));
    }

    // Flat virtualized row model: only ~12-15 visible delegates exist at once
    readonly property var filteredRows: {
        const q = root.searchQuery.trim().toLowerCase();
        const catFilter = root.activeCategory;
        const grouped = {};
        for (let i = 0; i < indexedShortcuts.length; i++) {
            const item = indexedShortcuts[i];
            if (catFilter !== "all" && item.category !== catFilter)
                continue;
            if (q && !item.haystack.includes(q))
                continue;
            if (!grouped[item.category])
                grouped[item.category] = [];
            grouped[item.category].push(item);
        }

        const rows = [];
        let firstCat = true;
        for (let c = 0; c < categories.length; c++) {
            const cat = categories[c];
            if (cat.id === "all")
                continue;
            const list = grouped[cat.id];
            if (!list || list.length === 0)
                continue;
            rows.push({
                isHeader: true,
                title: cat.title,
                icon: cat.icon,
                count: list.length,
                isFirst: firstCat
            });
            firstCat = false;
            for (let j = 0; j < list.length; j++) {
                rows.push({
                    isHeader: false,
                    parts: list[j].parts,
                    desc: list[j].desc,
                    stripe: j % 2 === 1,
                    isLast: j === list.length - 1
                });
            }
        }
        return rows;
    }

    readonly property real marginPad: Math.round(64 * Tokens.uiScale)
    readonly property real targetWidth: {
        const preferred = Math.round(1040 * Tokens.uiScale);
        if (availableWidth <= 0)
            return preferred;
        return Math.max(Math.round(360 * Tokens.uiScale), Math.min(preferred, availableWidth - marginPad));
    }
    readonly property real targetHeight: {
        const preferred = Math.round(760 * Tokens.uiScale);
        if (availableHeight <= 0)
            return preferred;
        return Math.max(Math.round(300 * Tokens.uiScale), Math.min(preferred, availableHeight - marginPad));
    }

    function focusSearch(): void {
        const win = searchField.window;
        if (win && typeof win.requestActivate === "function")
            win.requestActivate();
        searchField.forceActiveFocus();
    }

    function scrollBy(delta: real): void {
        const maxY = Math.max(0, shortcutList.contentHeight - shortcutList.height);
        shortcutList.contentY = Math.max(0, Math.min(maxY, shortcutList.contentY + delta));
    }

    function handleKeyPress(event: var): void {
        if (!event)
            return;
        if (event.key === Qt.Key_Escape) {
            if (searchField.text.length > 0) {
                searchField.clear();
            } else {
                root.visibilities.hotkeys = false;
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Down) {
            scrollBy(Math.round(48 * Tokens.uiScale));
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Up) {
            scrollBy(-Math.round(48 * Tokens.uiScale));
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_PageDown) {
            scrollBy(shortcutList.height * 0.8);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_PageUp) {
            scrollBy(-shortcutList.height * 0.8);
            event.accepted = true;
            return;
        }

        // Automatically capture typing into searchField even if another child had focus
        if (!searchField.activeFocus) {
            if (event.key === Qt.Key_Backspace) {
                focusSearch();
                if (searchField.text.length > 0) {
                    searchField.text = searchField.text.slice(0, -1);
                    searchField.cursorPosition = searchField.text.length;
                }
                event.accepted = true;
                return;
            }
            const hasControlMod = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
            const isPrintable = event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32;
            if (!hasControlMod && isPrintable && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Tab) {
                focusSearch();
                searchField.text += event.text;
                searchField.cursorPosition = searchField.text.length;
                event.accepted = true;
                return;
            }
        }
    }

    width: targetWidth
    height: targetHeight
    implicitWidth: targetWidth
    implicitHeight: targetHeight
    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surface
    border.width: 1
    border.color: Colours.palette.m3outlineVariant

    focus: true
    Keys.onPressed: event => root.handleKeyPress(event)

    Component.onCompleted: {
        if (root.visibilities?.hotkeys) {
            Qt.callLater(root.focusSearch);
            focusRetryTimer.restart();
        }
    }

    Timer {
        id: focusRetryTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root.visibilities?.hotkeys && !searchField.activeFocus)
                root.focusSearch();
        }
    }

    Connections {
        target: root.visibilities
        function onHotkeysChanged(): void {
            if (root.visibilities.hotkeys) {
                searchField.clear();
                root.searchQuery = "";
                root.activeCategory = "all";
                shortcutList.contentY = 0;
                Qt.callLater(root.focusSearch);
                focusRetryTimer.restart();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        // Top Header
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Rectangle {
                implicitWidth: Math.round(44 * Tokens.uiScale)
                implicitHeight: Math.round(44 * Tokens.uiScale)
                radius: Tokens.rounding.medium
                color: Colours.tPalette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "keyboard"
                    fontStyle: Tokens.font.icon.large
                    color: Colours.palette.m3primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: qsTr("Important Hotkeys")
                    font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: qsTr("Niri & Caelestia Cheatsheet • Start typing to filter • Esc to close")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            TextButton {
                text: qsTr("Tutorial")
                type: TextButton.Tonal
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                onClicked: {
                    root.visibilities.hotkeys = false;
                    root.visibilities.tutorial = true;
                }
            }

            IconButton {
                icon: "close"
                type: IconButton.Tonal
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                onClicked: root.visibilities.hotkeys = false
            }
        }

        // Search Bar
        SearchBar {
            id: searchField
            Layout.fillWidth: true
            placeholderText: qsTr("Search hotkeys or descriptions...")
            onTextChanged: {
                root.searchQuery = text;
                shortcutList.contentY = 0;
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Up || event.key === Qt.Key_Down || event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown)
                    root.handleKeyPress(event);
            }
        }

        // Filter Chips Row
        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: root.categories

                Chip {
                    required property var modelData

                    text: modelData.title
                    icon: modelData.icon
                    selected: root.activeCategory === modelData.id
                    onClicked: {
                        root.activeCategory = modelData.id;
                        shortcutList.contentY = 0;
                        root.focusSearch();
                    }
                }
            }
        }

        // Divider
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Colours.palette.m3outlineVariant
            opacity: 0.5
        }

        // Virtualized Shortcut List (fast open, instant typing/filtering)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty state when search yields no matches
            ColumnLayout {
                anchors.centerIn: parent
                visible: root.filteredRows.length === 0
                spacing: Tokens.spacing.small

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "search_off"
                    fontStyle: Tokens.font.icon.extraLarge
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("No hotkeys matched \"%1\"").arg(root.searchQuery)
                    font: Tokens.font.title.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            ListView {
                id: shortcutList

                anchors.fill: parent
                visible: root.filteredRows.length > 0
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: Math.round(160 * Tokens.uiScale)
                spacing: 0
                model: root.filteredRows

                ScrollBar.vertical: StyledScrollBar {
                    flickable: shortcutList
                }

                delegate: Item {
                    id: rowDelegate

                    required property var modelData
                    readonly property real listInnerWidth: Math.max(0, shortcutList.width - Tokens.padding.medium)
                    readonly property real topGap: modelData.isHeader && !modelData.isFirst ? Tokens.spacing.medium : 0
                    readonly property real bottomGap: !modelData.isHeader && modelData.isLast ? Tokens.padding.small : 0

                    width: listInnerWidth
                    height: (modelData.isHeader ? headerBox.height : itemBox.height) + topGap + bottomGap

                    // Category header delegate
                    Rectangle {
                        id: headerBox

                        visible: rowDelegate.modelData.isHeader
                        y: rowDelegate.topGap
                        width: parent.width
                        height: Math.round(38 * Tokens.uiScale)
                        topLeftRadius: Tokens.rounding.medium
                        topRightRadius: Tokens.rounding.medium
                        color: Colours.tPalette.m3surfaceContainerLow
                        border.width: 1
                        border.color: Colours.palette.m3outlineVariant

                        // Cover bottom border seam so header visually merges with its items
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 1
                            anchors.rightMargin: 1
                            height: 2
                            color: Colours.tPalette.m3surfaceContainerLow
                        }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: Tokens.padding.medium
                            spacing: Tokens.spacing.small

                            MaterialIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowDelegate.modelData.icon ?? ""
                                fontStyle: Tokens.font.icon.medium
                                color: Colours.palette.m3primary
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowDelegate.modelData.title ?? ""
                                font: Tokens.font.title.builders.small.weight(Font.Bold).build()
                                color: Colours.palette.m3primary
                                renderType: Text.NativeRendering
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowDelegate.modelData.count !== undefined ? `(${rowDelegate.modelData.count})` : ""
                                font: Tokens.font.body.small
                                color: Colours.palette.m3outline
                                renderType: Text.NativeRendering
                            }
                        }
                    }

                    // Shortcut item delegate
                    Rectangle {
                        id: itemBox

                        visible: !rowDelegate.modelData.isHeader
                        width: parent.width
                        height: Math.max(Math.round(36 * Tokens.uiScale), badge.implicitHeight + Tokens.padding.small)
                        bottomLeftRadius: rowDelegate.modelData.isLast ? Tokens.rounding.medium : 0
                        bottomRightRadius: rowDelegate.modelData.isLast ? Tokens.rounding.medium : 0
                        color: Colours.tPalette.m3surfaceContainerLow
                        border.width: 1
                        border.color: Colours.palette.m3outlineVariant

                        // Hide top border seam between rows
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 1
                            anchors.rightMargin: 1
                            height: 2
                            color: Colours.tPalette.m3surfaceContainerLow
                        }

                        // Hide bottom border seam unless last row in category
                        Rectangle {
                            visible: !rowDelegate.modelData.isLast
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 1
                            anchors.rightMargin: 1
                            height: 2
                            color: Colours.tPalette.m3surfaceContainerLow
                        }

                        // Inner alternating stripe pill
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.small
                            anchors.rightMargin: Tokens.padding.small
                            anchors.topMargin: 2
                            anchors.bottomMargin: rowDelegate.modelData.isLast ? Tokens.padding.extraSmall : 2
                            radius: Tokens.rounding.small
                            color: rowDelegate.modelData.stripe ? Colours.tPalette.m3surfaceContainer : "transparent"

                            KeyBadge {
                                id: badge
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: Tokens.padding.small
                                parts: rowDelegate.modelData.parts ?? []
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: badge.right
                                anchors.leftMargin: Tokens.spacing.medium
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.padding.small
                                text: rowDelegate.modelData.desc ?? ""
                                font: Tokens.font.body.small
                                color: Colours.palette.m3onSurface
                                elide: Text.ElideRight
                                renderType: Text.NativeRendering
                            }
                        }
                    }
                }
            }
        }
    }
}
