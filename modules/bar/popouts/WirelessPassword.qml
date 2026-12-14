pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property PopoutState popouts
    property var network: null
    property bool isClosing: false
    property bool showPassword: false

    readonly property bool shouldBeVisible: root.popouts.currentName === "wirelesspassword"

    function resolveNetworkFromSibling(): void {
        const contentContainer = root.parent?.parent;
        if (contentContainer && contentContainer.children) {
            for (let i = 0; i < contentContainer.children.length; i++) {
                const c = contentContainer.children[i];
                if (c && c.name === "network" && c.item && c.item.passwordNetwork) {
                    root.network = c.item.passwordNetwork;
                    return;
                }
            }
        }
    }

    function checkConnectionStatus(): void {
        if (!root.shouldBeVisible || !connectButton.connecting) {
            return;
        }

        const isConnected = root.network && Nmcli.active && Nmcli.active.ssid && Nmcli.active.ssid.toLowerCase().trim() === root.network.ssid.toLowerCase().trim();

        if (isConnected) {
            connectionSuccessTimer.start();
            return;
        }

        if (Nmcli.pendingConnection === null && connectButton.connecting) {
            if (connectionMonitor.repeatCount > 10) {
                failConnection();
            }
        }
    }

    function failConnection(): void {
        connectionMonitor.stop();
        connectButton.connecting = false;
        connectButton.hasError = true;
        passwordField.isError = true;
        passwordField.forceActiveFocus();
        if (root.network && root.network.ssid) {
            Nmcli.forgetNetwork(root.network.ssid);
        }
    }

    function submit(): void {
        if (!root.network || connectButton.connecting) {
            return;
        }

        const password = passwordField.text;
        if (!password || password.length === 0) {
            passwordField.isError = true;
            passwordField.forceActiveFocus();
            return;
        }

        connectButton.hasError = false;
        passwordField.isError = false;
        connectButton.connecting = true;

        NetworkConnection.connectWithPassword(root.network, password, result => {
            if (!connectButton.connecting) {
                return;
            }

            if (result && result.success) {
                root.closeDialog();
            } else {
                root.failConnection();
            }
        });

        connectionMonitor.start();
    }

    function closeDialog(): void {
        if (isClosing) {
            return;
        }

        isClosing = true;
        passwordField.text = "";
        passwordField.isError = false;
        showPassword = false;
        connectButton.connecting = false;
        connectButton.hasError = false;
        connectionMonitor.stop();

        if (root.popouts.currentName === "wirelesspassword") {
            root.popouts.currentName = "network";
        }
    }

    spacing: Tokens.spacing.medium
    implicitWidth: Math.round(400 * Tokens.uiScale)
    implicitHeight: content.implicitHeight + Tokens.padding.extraLargeIncreased
    visible: shouldBeVisible || isClosing
    enabled: shouldBeVisible && !isClosing
    focus: enabled

    Component.onCompleted: {
        if (shouldBeVisible) {
            resolveNetworkFromSibling();
            focusTimer.start();
        }
    }

    onShouldBeVisibleChanged: {
        if (shouldBeVisible) {
            isClosing = false;
            passwordField.text = "";
            passwordField.isError = false;
            connectButton.hasError = false;
            resolveNetworkFromSibling();
            focusTimer.start();
        }
    }

    Keys.onEscapePressed: closeDialog()

    Connections {
        function onCurrentNameChanged() {
            if (root.popouts.currentName === "wirelesspassword") {
                Qt.callLater(() => {
                    root.resolveNetworkFromSibling();
                    focusTimer.start();
                });
            }
        }

        target: root.popouts
    }

    Timer {
        id: focusTimer

        interval: 80
        onTriggered: {
            const win = root.QsWindow.window;
            if (win && win.requestActivate) {
                win.requestActivate();
            }
            passwordField.forceActiveFocus();
        }
    }

    StyledRect {
        Layout.fillWidth: true
        Layout.preferredWidth: Math.round(400 * Tokens.uiScale)
        implicitHeight: content.implicitHeight + Tokens.padding.extraLargeIncreased
        radius: Tokens.rounding.large
        color: Colours.tPalette.m3surfaceContainer
        visible: root.shouldBeVisible || root.isClosing
        opacity: root.shouldBeVisible && !root.isClosing ? 1 : 0
        scale: root.shouldBeVisible && !root.isClosing ? 1 : 0.7
        Keys.onEscapePressed: root.closeDialog()

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }

        ParallelAnimation {
            running: root.isClosing
            onFinished: {
                if (root.isClosing) {
                    root.isClosing = false;
                }
            }

            Anim {
                type: Anim.DefaultEffects
                target: parent
                property: "opacity"
                to: 0
            }
            Anim {
                target: parent
                property: "scale"
                to: 0.7
            }
        }

        ColumnLayout {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.large

            spacing: Tokens.spacing.medium

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "lock"
                fontStyle: Tokens.font.icon.builders.extraLarge.scale(2).build()
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("Enter password")
                font: Tokens.font.body.builders.large.weight(Font.Medium).build()
            }

            StyledText {
                id: networkNameText

                Layout.alignment: Qt.AlignHCenter
                text: {
                    if (root.network) {
                        const ssid = root.network.ssid;
                        if (ssid && ssid.length > 0) {
                            // TRANSLATORS: %1 = the network SSID
                            return Tr.tr("Network: %1").arg(ssid);
                        }
                    }
                    return Tr.tr("Unknown network");
                }
                color: Colours.palette.m3outline
                font: Tokens.font.body.small
            }

            Timer {
                property int attempts: 0

                interval: 50
                running: root.shouldBeVisible && (!root.network || !root.network.ssid)
                repeat: true
                onTriggered: {
                    attempts++;
                    root.resolveNetworkFromSibling();
                    if ((root.network && root.network.ssid) || attempts >= 20) {
                        stop();
                        attempts = 0;
                    }
                }
                onRunningChanged: {
                    if (!running) {
                        attempts = 0;
                    }
                }
            }

            StyledText {
                id: statusText

                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Tokens.spacing.small
                visible: connectButton.connecting || connectButton.hasError
                text: {
                    if (connectButton.hasError) {
                        return Tr.tr("Connection failed. Please check your password and try again.");
                    }
                    if (connectButton.connecting) {
                        return Tr.tr("Connecting...");
                    }
                    return "";
                }
                color: connectButton.hasError ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.builders.small.weight(Font.Normal).build()
                wrapMode: Text.WordWrap
                Layout.maximumWidth: parent.width - Tokens.padding.extraLargeIncreased
            }

            RowLayout {
                Layout.topMargin: Tokens.spacing.small
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                StyledTextField {
                    id: passwordField

                    Layout.fillWidth: true
                    enabled: !connectButton.connecting
                    placeholderText: Tr.tr("Password")
                    leadingIcon: "key"
                    echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                    errorText: connectButton.hasError ? Tr.tr("Check password and try again") : Tr.tr("Password is required")

                    onTextEdited: {
                        if (connectButton.hasError)
                            connectButton.hasError = false;
                    }
                    onAccepted: root.submit()
                    Keys.onEscapePressed: root.closeDialog()
                }

                IconButton {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: Math.max(0, Math.round((passwordField.implicitHeight - passwordField.supportingTextOffset - implicitHeight) / 2))
                    type: IconButton.Tonal
                    icon: root.showPassword ? "visibility_off" : "visibility"
                    onClicked: {
                        root.showPassword = !root.showPassword;
                        passwordField.forceActiveFocus();
                    }
                }
            }

            RowLayout {
                Layout.topMargin: Tokens.spacing.medium
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                TextButton {
                    id: cancelButton

                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
                    inactiveColour: Colours.palette.m3secondaryContainer
                    inactiveOnColour: Colours.palette.m3onSecondaryContainer
                    text: Tr.trCtx("Cancel", "button")

                    onClicked: root.closeDialog()
                }

                TextButton {
                    id: connectButton

                    property bool connecting: false
                    property bool hasError: false

                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
                    inactiveColour: Colours.palette.m3primary
                    inactiveOnColour: Colours.palette.m3onPrimary
                    text: connecting ? Tr.tr("Connecting...") : Tr.tr("Connect")
                    disabled: passwordField.text.length === 0 || connecting

                    onClicked: root.submit()
                }
            }
        }
    }

    Timer {
        id: connectionMonitor

        property int repeatCount: 0

        interval: 1000
        repeat: true
        triggeredOnStart: false

        onTriggered: {
            repeatCount++;
            root.checkConnectionStatus();
        }

        onRunningChanged: {
            if (!running) {
                repeatCount = 0;
            }
        }
    }

    Timer {
        id: connectionSuccessTimer

        interval: 500
        onTriggered: {
            if (root.shouldBeVisible && Nmcli.active && Nmcli.active.ssid) {
                const stillConnected = Nmcli.active.ssid.toLowerCase().trim() === root.network.ssid.toLowerCase().trim();
                if (stillConnected) {
                    connectionMonitor.stop();
                    connectButton.connecting = false;
                    root.closeDialog();
                }
            }
        }
    }

    Connections {
        function onActiveChanged() {
            if (root.shouldBeVisible) {
                root.checkConnectionStatus();
            }
        }

        function onConnectionFailed(ssid: string) {
            if (root.shouldBeVisible && root.network && root.network.ssid === ssid && connectButton.connecting) {
                root.failConnection();
            }
        }

        target: Nmcli
    }
}
