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
import qs.modules.nexus.common

// Sub-page for entering a Wi-Fi password when connecting to an unsaved secured
// network from NetworkList (NetworkPage or AllNetworksPage).
PageBase {
    id: root

    readonly property string ssid: nState.selectedNetworkSsid
    readonly property var ap: Nmcli.findNetwork(root.ssid)
    property bool showPassword: false
    property bool connecting: false
    property bool failed: false
    property bool success: false

    function submit(): void {
        if (root.connecting || !root.ssid)
            return;

        if (passwordField.text.length === 0) {
            passwordField.isError = true;
            passwordField.forceActiveFocus();
            return;
        }

        root.failed = false;
        root.connecting = true;

        const target = root.ap ?? {
            ssid: root.ssid,
            bssid: ""
        };
        NetworkConnection.connectWithPassword(target, passwordField.text, result => {
            if (!root.connecting)
                return;

            root.connecting = false;
            if (result && result.success) {
                root.success = true;
                root.nState.closeSubPage();
            } else {
                root.failed = true;
                passwordField.isError = true;
                passwordField.forceActiveFocus();
                Nmcli.forgetNetwork(root.ssid);
            }
        });
    }

    title: root.ssid || Tr.tr("Connect to network")
    isSubPage: true

    Component.onCompleted: focusTimer.start()
    Keys.onEscapePressed: root.nState.closeSubPage()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Timer {
            id: focusTimer

            interval: 80
            onTriggered: {
                const win = root.QsWindow.window;
                if (win && win.requestActivate)
                    win.requestActivate();
                passwordField.forceActiveFocus();
            }
        }

        Connections {
            function onActiveChanged(): void {
                if (root.connecting && Nmcli.active && Nmcli.active.ssid === root.ssid) {
                    root.connecting = false;
                    root.success = true;
                    root.nState.closeSubPage();
                }
            }

            function onConnectionFailed(ssid: string): void {
                if (root.connecting && ssid === root.ssid) {
                    root.connecting = false;
                    root.failed = true;
                    passwordField.isError = true;
                    passwordField.forceActiveFocus();
                    Nmcli.forgetNetwork(ssid);
                }
            }

            target: Nmcli
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.extraSmall
            text: {
                const details = [root.ap?.band, root.ap?.security].filter(Boolean).join(" • ");
                return details ? Tr.tr("Enter the Wi-Fi password to connect (%1).").arg(details) : Tr.tr("Enter the Wi-Fi password to connect.");
            }
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledTextField {
                id: passwordField

                Layout.fillWidth: true
                enabled: !root.connecting
                placeholderText: Tr.tr("Password")
                leadingIcon: "key"
                echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                supportingText: Tr.tr("WPA passwords are at least 8 characters")
                errorText: root.failed ? Tr.tr("Connection failed — check password and try again") : Tr.tr("Password is required")

                onAccepted: root.submit()
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: Math.max(0, Math.round((passwordField.implicitHeight - passwordField.supportingTextOffset - implicitHeight) / 2))
                type: IconButton.Tonal
                icon: root.showPassword ? "visibility_off" : "visibility"
                onClicked: root.showPassword = !root.showPassword
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: Tokens.spacing.extraSmall - parent.spacing
            spacing: Tokens.spacing.small

            TextButton {
                Layout.fillHeight: true
                isRound: true
                horizontalPadding: Tokens.padding.extraLarge
                type: TextButton.Tonal
                text: Tr.trCtx("Cancel", "button")
                onClicked: root.nState.closeSubPage()
            }

            ButtonBase {
                id: connectBtn

                shapeMorph: true
                isRound: true
                inactiveColour: Colours.palette.m3primary
                inactiveOnColour: Colours.palette.m3onPrimary
                stateLayer.disabled: root.connecting || passwordField.text.length === 0

                implicitWidth: connectMetrics.width + Tokens.padding.extraLarge * 2
                implicitHeight: connectMetrics.height + Tokens.padding.medium * 2

                onClicked: {
                    if (!root.connecting && passwordField.text.length > 0)
                        root.submit();
                }

                TextMetrics {
                    id: connectMetrics

                    text: Tr.tr("Connect")
                    font: connectBtn.font
                }

                AnimLoader {
                    anchors.centerIn: parent
                    sourceComp: root.connecting ? connectLoadingComp : connectTextComp
                    outAnimType: Anim.SlowEffects
                    inAnimType: Anim.SlowEffects
                }

                Component {
                    id: connectLoadingComp

                    LoadingIndicator {
                        implicitSize: Math.round(Tokens.font.body.medium.pointSize * 1.4)
                        color: connectBtn.onColour
                    }
                }

                Component {
                    id: connectTextComp

                    StyledText {
                        text: connectMetrics.text
                        font: connectBtn.font
                        color: connectBtn.onColour
                    }
                }
            }
        }
    }
}
