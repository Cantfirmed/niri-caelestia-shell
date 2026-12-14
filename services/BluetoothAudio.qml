pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.utils
import qs.services

Singleton {
    id: root

    property list<var> cards: []
    property string selectedCardAddress: ""

    // Tracked connect/disconnect/pair state
    property string busyAddress: ""
    property string busyAction: "" // "connecting" | "disconnecting" | "pairing" | ""
    property string lastErrorAddress: ""
    property string lastErrorMessage: ""

    // Tracked profile switch state
    property string switchingCardName: ""
    property string switchingProfileId: ""

    // Internal post-connect audio verification state
    property string _verifyAudioAddr: ""
    property string _verifyAudioName: ""
    property int _verifyAudioAttempts: 0
    property var _pendingAdapterConnectDevice: null
    property bool _pendingProfileSilent: false
    property string _pendingProfileCodec: ""
    property string _pendingProfileCardDesc: ""
    property string _pendingProfileCardAddr: ""
    property bool _pendingProfileSetDefault: false

    readonly property var activeCard: {
        if (cards.length === 0)
            return null;
        const sinkName = (Pipewire.defaultAudioSink?.name ?? "").toLowerCase();
        for (const card of cards) {
            const addrClean = card.address ? card.address.replace(/:/g, "_").toLowerCase() : "";
            if (addrClean && sinkName.includes(addrClean))
                return card;
        }
        return cards[0];
    }

    readonly property var selectedCard: {
        if (cards.length === 0)
            return null;
        if (selectedCardAddress) {
            const target = selectedCardAddress.toLowerCase();
            for (const card of cards) {
                if ((card.address || "").toLowerCase() === target)
                    return card;
            }
        }
        return activeCard;
    }

    readonly property bool hasBluetoothAudio: cards.length > 0
    readonly property bool isRefreshing: pactlProc.running

    function normalizeAddr(addr: string): string {
        return (addr || "").trim().toLowerCase();
    }

    function addrToUnderscore(addr: string): string {
        return normalizeAddr(addr).replace(/:/g, "_");
    }

    function isAudioDevice(device: BluetoothDevice): bool {
        if (!device)
            return false;
        const icon = (device.icon || "").toLowerCase();
        const mapped = Icons.getBluetoothIcon(icon);
        if (mapped === "headphones" || mapped === "speaker")
            return true;
        if (icon.includes("head") || icon.includes("audio") || icon.includes("speaker"))
            return true;
        return getCardForDevice(device) !== null;
    }

    function getCardForDevice(device: BluetoothDevice): var {
        if (!device)
            return null;
        const devAddr = normalizeAddr(device.address);
        for (const card of cards) {
            if (normalizeAddr(card.address) === devAddr)
                return card;
        }
        return null;
    }

    function getDeviceForCard(card: var): BluetoothDevice {
        if (!card || !card.address)
            return null;
        const target = normalizeAddr(card.address);
        for (const dev of Bluetooth.devices.values) { // qmllint disable unresolved-type
            if (normalizeAddr(dev.address) === target)
                return dev;
        }
        return null;
    }

    function isCardActiveOutput(card: var): bool {
        if (!card || !card.address)
            return false;
        const sinkName = (Pipewire.defaultAudioSink?.name ?? "").toLowerCase();
        const addrClean = addrToUnderscore(card.address);
        return addrClean.length > 0 && sinkName.includes(addrClean);
    }

    function isDeviceBusy(device: BluetoothDevice): bool {
        if (!device)
            return false;
        if (device.state === BluetoothDeviceState.Connecting || device.state === BluetoothDeviceState.Disconnecting || device.pairing) // qmllint disable unresolved-type
            return true;
        return busyAddress.length > 0 && busyAddress === normalizeAddr(device.address);
    }

    function deviceBusyLabel(device: BluetoothDevice): string {
        if (!device)
            return "";
        const addr = normalizeAddr(device.address);
        if (device.pairing || (busyAddress === addr && busyAction === "pairing"))
            return Tr.tr("Pairing…");
        if (device.state === BluetoothDeviceState.Disconnecting || (busyAddress === addr && busyAction === "disconnecting")) // qmllint disable unresolved-type
            return Tr.tr("Disconnecting…");
        if (device.state === BluetoothDeviceState.Connecting || (busyAddress === addr && busyAction === "connecting")) // qmllint disable unresolved-type
            return Tr.tr("Connecting…");
        return "";
    }

    function deviceError(device: BluetoothDevice): string {
        if (!device || !lastErrorAddress)
            return "";
        return normalizeAddr(device.address) === lastErrorAddress ? lastErrorMessage : "";
    }

    function clearError(): void {
        lastErrorAddress = "";
        lastErrorMessage = "";
        errorClearTimer.stop();
    }

    function setAdapterEnabled(enabled: bool): void {
        if (enabled)
            unblockOnlyProc.running = true;
        const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
        if (adapter)
            adapter.enabled = enabled;
    }

    function setError(addr: string, devName: string, message: string, isWarning = false): void {
        lastErrorAddress = normalizeAddr(addr);
        lastErrorMessage = message;
        errorClearTimer.restart();
        Toaster.toast(
            isWarning ? Tr.tr("Bluetooth audio warning") : Tr.tr("Bluetooth connection failed"),
            devName ? Tr.tr("%1: %2").arg(devName).arg(message) : message,
            isWarning ? "headset_off" : "bluetooth_disabled",
            isWarning ? Toast.Warning : Toast.Error
        );
    }

    function refresh(): void {
        if (!pactlProc.running)
            pactlProc.running = true;
    }

    function scheduleRefresh(): void {
        refreshDebounceTimer.restart();
        followUpRefreshTimer.restart();
    }

    function selectCardForDevice(device: BluetoothDevice): void {
        if (device?.address)
            selectedCardAddress = device.address;
    }

    function useAddressAsAudioOutput(address: string): void {
        if (!address)
            return;
        const addrClean = addrToUnderscore(address);
        Audio.refreshNodes();
        for (const sink of Audio.sinks) {
            if ((sink?.name ?? "").toLowerCase().includes(addrClean)) {
                Audio.setAudioSink(sink);
                return;
            }
        }
        // Fallback via pactl in case Pipewire.nodes hasn't registered the new node yet
        if (!setDefaultSinkProc.running) {
            setDefaultSinkProc.command = [
                "sh", "-c",
                'sink=$(pactl list short sinks 2>/dev/null | awk -v m="$1" \'tolower($2) ~ tolower(m) {print $2; exit}\'); [ -n "$sink" ] && pactl set-default-sink "$sink"',
                "_", addrClean
            ];
            setDefaultSinkProc.running = true;
        }
    }

    function useCardAsOutput(card: var): void {
        if (!card)
            return;
        if ((!card.activeProfile || card.activeProfile === "off") && card.profiles && card.profiles.length > 0) {
            setProfile(card.name, card.profiles[0].id, false, true);
            return;
        }
        useAddressAsAudioOutput(card.address);
    }

    function friendlyBluetoothError(rawOutput: string, exitCode: int): string {
        const clean = rawOutput.replace(/\x1b\[[0-9;]*[a-zA-Z]/g, "").trim();
        const lower = clean.toLowerCase();
        if (exitCode === 124 || lower.includes("page-timeout") || lower.includes("timed out") || lower.includes("host is down"))
            return Tr.tr("Device unreachable — check power and range");
        if (lower.includes("profile-unavailable") || lower.includes("protocol not available"))
            return Tr.tr("Audio profile unavailable — try reconnecting");
        if (lower.includes("connection-refused") || lower.includes("refused"))
            return Tr.tr("Connection refused by device");
        if (lower.includes("authentication") || lower.includes("auth"))
            return Tr.tr("Authentication failed — try pairing again");
        if (lower.includes("not available"))
            return Tr.tr("Device not found by adapter");
        if (lower.includes("not ready") || lower.includes("no default controller"))
            return Tr.tr("Bluetooth adapter is not ready");
        if (lower.includes("in progress"))
            return Tr.tr("Connection already in progress");

        const lines = clean.split(/\r?\n/).map(l => l.trim()).filter(l => l.length > 0);
        for (let i = lines.length - 1; i >= 0; i--) {
            if (lines[i].toLowerCase().includes("failed"))
                return lines[i].replace(/^Failed to (connect|disconnect|pair):\s*/i, "");
        }
        return Tr.tr("Could not complete Bluetooth operation");
    }

    function toggleDevice(device: BluetoothDevice): void {
        if (!device)
            return;
        if (device.state === BluetoothDeviceState.Connected || device.connected) // qmllint disable unresolved-type
            disconnectDevice(device);
        else
            connectDevice(device);
    }

    function connectDevice(device: BluetoothDevice): void {
        if (!device || !device.address)
            return;
        if (btActionProc.running || isDeviceBusy(device))
            return;

        clearError();
        const addr = device.address;
        const devName = device.name || addr;

        if (device.blocked) {
            setError(addr, devName, Tr.tr("Device is blocked — unblock it in device settings"));
            return;
        }

        const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
        if (!adapter || !adapter.enabled) {
            _pendingAdapterConnectDevice = device;
            busyAddress = normalizeAddr(addr);
            busyAction = "connecting";
            unblockAndEnableProc.running = true;
            return;
        }

        _startConnectProcess(device);
    }

    function _startConnectProcess(device: BluetoothDevice): void {
        if (!device || !device.address)
            return;
        const addr = device.address;
        const devName = device.name || addr;
        const needsPair = !device.bonded && !device.paired;

        busyAddress = normalizeAddr(addr);
        busyAction = needsPair ? "pairing" : "connecting";
        btActionProc.targetAddr = addr;
        btActionProc.targetName = devName;
        btActionProc.targetIsAudio = isAudioDevice(device);
        btActionProc.actionKind = busyAction;
        btActionProc.outputText = "";

        if (needsPair) {
            btActionProc.command = [
                "timeout", "20", "sh", "-c",
                'bluetoothctl trust "$1" >/dev/null 2>&1; bluetoothctl pair "$1" && bluetoothctl connect "$1"',
                "_", addr
            ];
        } else {
            btActionProc.command = ["timeout", "15", "bluetoothctl", "connect", addr];
        }
        btActionProc.running = true;
    }

    function disconnectDevice(device: BluetoothDevice): void {
        if (!device || !device.address)
            return;
        if (btActionProc.running || isDeviceBusy(device))
            return;

        clearError();
        const addr = device.address;
        const devName = device.name || addr;

        // Stop any pending audio verification for this device
        if (_verifyAudioAddr === normalizeAddr(addr)) {
            _verifyAudioAddr = "";
            audioVerifyTimer.stop();
        }

        busyAddress = normalizeAddr(addr);
        busyAction = "disconnecting";
        btActionProc.targetAddr = addr;
        btActionProc.targetName = devName;
        btActionProc.targetIsAudio = false;
        btActionProc.actionKind = "disconnecting";
        btActionProc.outputText = "";
        btActionProc.command = ["timeout", "10", "bluetoothctl", "disconnect", addr];
        btActionProc.running = true;
    }

    function parseCodecProfile(pname: string, pinfo: var): var {
        const desc = pinfo.description || "";
        const match = desc.match(/codec\s+([^)]+)/i);
        let codec = match ? match[1].trim() : "";
        if (!codec) {
            if (pname === "a2dp-sink") {
                codec = desc.toLowerCase().includes("aptx") ? "aptX HD" : "A2DP Sink";
            } else if (pname.startsWith("a2dp-sink-")) {
                const sub = pname.slice("a2dp-sink-".length);
                if (sub === "sbc_xq")
                    codec = "SBC-XQ";
                else if (sub === "aptx")
                    codec = "aptX";
                else if (sub === "aptx_hd")
                    codec = "aptX HD";
                else
                    codec = sub.toUpperCase();
            } else if (pname.startsWith("headset-")) {
                codec = "Headset (" + pname.slice("headset-".length) + ")";
            } else {
                codec = desc;
            }
        }
        if (codec === "MSBC")
            codec = "mSBC";

        const isHeadset = pname.toLowerCase().includes("headset") ||
            desc.toLowerCase().includes("hsp") ||
            desc.toLowerCase().includes("hfp");

        const avail = pinfo.available !== false && pinfo.available !== "no";

        return {
            id: pname,
            codec: codec,
            description: desc,
            isHeadset: isHeadset,
            mode: isHeadset ? Tr.trCtx("Headset / Mic (HFP)", "audio codec mode") : Tr.trCtx("High Fidelity (A2DP)", "audio codec mode"),
            priority: pinfo.priority || 0,
            available: avail
        };
    }

    function parseCards(data: var): void {
        if (!Array.isArray(data))
            return;
        const result = [];
        for (const card of data) {
            const isBt = (card.properties && card.properties["device.bus"] === "bluetooth") ||
                (card.name && card.name.startsWith("bluez_card"));
            if (!isBt)
                continue;

            const cardName = card.name;
            const props = card.properties || {};
            const desc = props["device.description"] || props["device.alias"] || cardName;
            const address = props["api.bluez5.address"] || props["device.string"] || "";
            const activeProfile = card.active_profile || "";

            const profiles = [];
            const rawProfiles = card.profiles || {};
            for (const [pname, pinfo] of Object.entries(rawProfiles)) {
                if (pname === "off" || pname === "pro-audio")
                    continue;
                const parsed = parseCodecProfile(pname, pinfo);
                if (!parsed.available)
                    continue;
                profiles.push(parsed);
            }

            const rankCodec = function (c) {
                const lower = c.toLowerCase();
                if (lower.includes("ldac")) return 1;
                if (lower.includes("aptx hd") || lower === "aptx-hd") return 2;
                if (lower.includes("aptx adaptive")) return 3;
                if (lower.includes("aptx")) return 4;
                if (lower.includes("aac")) return 5;
                if (lower.includes("sbc-xq")) return 6;
                if (lower.includes("sbc")) return 7;
                if (lower.includes("opus")) return 8;
                if (lower.includes("lc3")) return 9;
                return 15;
            };

            profiles.sort((a, b) => {
                if (a.isHeadset !== b.isHeadset)
                    return a.isHeadset ? 1 : -1;
                const rankA = rankCodec(a.codec);
                const rankB = rankCodec(b.codec);
                if (rankA !== rankB)
                    return rankA - rankB;
                return b.priority - a.priority;
            });

            let activeCodecName = "";
            for (const p of profiles) {
                if (p.id === activeProfile) {
                    activeCodecName = p.codec;
                    break;
                }
            }

            result.push({
                index: card.index,
                name: cardName,
                description: desc,
                address: address,
                activeProfile: activeProfile,
                activeCodecName: activeCodecName,
                profiles: profiles
            });
        }
        root.cards = result;
        _checkAudioVerification();
    }

    function _checkAudioVerification(): void {
        if (!_verifyAudioAddr)
            return;

        let matchedCard = null;
        for (const card of cards) {
            if (normalizeAddr(card.address) === _verifyAudioAddr) {
                matchedCard = card;
                break;
            }
        }

        if (matchedCard) {
            const addr = _verifyAudioAddr;
            const name = _verifyAudioName || matchedCard.description;
            _verifyAudioAddr = "";
            _verifyAudioName = "";
            _verifyAudioAttempts = 0;
            audioVerifyTimer.stop();

            selectedCardAddress = matchedCard.address;

            if ((!matchedCard.activeProfile || matchedCard.activeProfile === "off") && matchedCard.profiles.length > 0) {
                // BlueZ connected ACL/LE but PipeWire left card profile off — activate best A2DP profile & route audio
                setProfile(matchedCard.name, matchedCard.profiles[0].id, false, true);
            } else {
                useAddressAsAudioOutput(addr);
                Toaster.toast(
                    Tr.tr("Bluetooth connected"),
                    matchedCard.activeCodecName
                        ? Tr.tr("%1 (%2)").arg(name).arg(matchedCard.activeCodecName)
                        : name,
                    "headphones",
                    Toast.Success
                );
            }
            return;
        }

        if (_verifyAudioAttempts < 4) {
            audioVerifyTimer.restart();
            return;
        }

        // Retries exhausted — check whether BlueZ dropped the connection or connected without audio profile
        const addr = _verifyAudioAddr;
        const name = _verifyAudioName;
        _verifyAudioAddr = "";
        _verifyAudioName = "";
        _verifyAudioAttempts = 0;
        audioVerifyTimer.stop();

        let dev = null;
        for (const d of Bluetooth.devices.values) { // qmllint disable unresolved-type
            if (normalizeAddr(d.address) === addr) {
                dev = d;
                break;
            }
        }

        if (dev && dev.connected) {
            setError(addr, name, Tr.tr("Connected without audio profile — reconnect or wake headset"), true);
        } else {
            setError(addr, name, Tr.tr("Disconnected before audio was ready"), false);
        }
    }

    function setProfile(cardName: string, profileId: string, silent = false, setDefaultAfter = false): void {
        if (!cardName || !profileId)
            return;

        let codecName = profileId;
        let cardDesc = cardName;
        let cardAddr = "";
        for (const c of root.cards) {
            if (c.name === cardName) {
                cardDesc = c.description;
                cardAddr = c.address;
                for (const p of c.profiles) {
                    if (p.id === profileId) {
                        codecName = p.codec;
                        break;
                    }
                }
                break;
            }
        }

        switchingCardName = cardName;
        switchingProfileId = profileId;
        _pendingProfileSilent = silent;
        _pendingProfileCodec = codecName;
        _pendingProfileCardDesc = cardDesc;
        _pendingProfileCardAddr = cardAddr;
        _pendingProfileSetDefault = setDefaultAfter;

        setProfileProc.errText = "";
        setProfileProc.command = ["pactl", "set-card-profile", cardName, profileId];
        setProfileProc.running = true;
    }

    // Watch individual device connected/state changes (Bluetooth.devices.valuesChanged
    // only fires on add/remove, NOT when a paired device connects or disconnects)
    Instantiator {
        model: Bluetooth.devices // qmllint disable unresolved-type
        delegate: Connections {
            required property BluetoothDevice modelData
            target: modelData
            function onConnectedChanged(): void {
                root.scheduleRefresh();
            }
            function onStateChanged(): void {
                if (modelData.state === BluetoothDeviceState.Connected || modelData.state === BluetoothDeviceState.Disconnected) // qmllint disable unresolved-type
                    root.scheduleRefresh();
            }
        }
    }

    Connections {
        target: Bluetooth.devices // qmllint disable unresolved-type
        function onValuesChanged(): void {
            root.scheduleRefresh();
        }
    }

    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged(): void {
            root.scheduleRefresh();
        }
    }

    Timer {
        id: refreshDebounceTimer
        interval: 450
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: followUpRefreshTimer
        interval: 1600
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: audioVerifyTimer
        interval: 750
        repeat: false
        onTriggered: {
            root._verifyAudioAttempts++;
            root.refresh();
        }
    }

    Timer {
        id: adapterReadyTimer
        interval: 700
        repeat: false
        onTriggered: {
            const dev = root._pendingAdapterConnectDevice;
            root._pendingAdapterConnectDevice = null;
            if (!dev)
                return;
            const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
            if (adapter && adapter.enabled) {
                root._startConnectProcess(dev);
            } else {
                root.busyAddress = "";
                root.busyAction = "";
                root.setError(dev.address, dev.name || dev.address, Tr.tr("Could not enable Bluetooth adapter"));
            }
        }
    }

    Timer {
        id: errorClearTimer
        interval: 8000
        repeat: false
        onTriggered: root.clearError()
    }

    Process {
        id: unblockOnlyProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: {
            const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
            if (adapter && !adapter.enabled)
                adapter.enabled = true;
        }
    }

    Process {
        id: unblockAndEnableProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: {
            const adapter = Bluetooth.defaultAdapter; // qmllint disable unresolved-type
            if (adapter && !adapter.enabled)
                adapter.enabled = true;
            adapterReadyTimer.restart();
        }
    }

    Process {
        id: btActionProc
        property string targetAddr: ""
        property string targetName: ""
        property bool targetIsAudio: false
        property string actionKind: ""
        property string outputText: ""

        stdout: SplitParser {
            onRead: data => btActionProc.outputText += data + "\n"
        }
        stderr: SplitParser {
            onRead: data => btActionProc.outputText += data + "\n"
        }

        onExited: (exitCode, exitStatus) => {
            const addr = btActionProc.targetAddr;
            const name = btActionProc.targetName;
            const isAudio = btActionProc.targetIsAudio;
            const action = btActionProc.actionKind;
            const combined = btActionProc.outputText;
            const lower = combined.toLowerCase();

            root.busyAddress = "";
            root.busyAction = "";

            const failed = exitCode !== 0 || lower.includes("failed to connect") || lower.includes("failed to disconnect") || lower.includes("failed to pair") || lower.includes("not available");

            if (failed) {
                root.setError(addr, name, root.friendlyBluetoothError(combined, exitCode));
                root.scheduleRefresh();
                return;
            }

            if (action === "disconnecting") {
                Toaster.toast(Tr.tr("Bluetooth disconnected"), name, "bluetooth_disabled");
                root.scheduleRefresh();
                return;
            }

            // Connect or pair+connect succeeded at BlueZ level
            if (isAudio) {
                root._verifyAudioAddr = root.normalizeAddr(addr);
                root._verifyAudioName = name;
                root._verifyAudioAttempts = 0;
                audioVerifyTimer.restart();
            } else {
                Toaster.toast(Tr.tr("Bluetooth connected"), name, "bluetooth_connected", Toast.Success);
                root.scheduleRefresh();
            }
        }
    }

    Process {
        id: setProfileProc
        property string errText: ""

        stderr: SplitParser {
            onRead: data => setProfileProc.errText = data.trim()
        }

        onExited: (exitCode, exitStatus) => {
            const cardName = root.switchingCardName;
            const profileId = root.switchingProfileId;
            const silent = root._pendingProfileSilent;
            const codec = root._pendingProfileCodec;
            const desc = root._pendingProfileCardDesc;
            const addr = root._pendingProfileCardAddr;
            const setDefault = root._pendingProfileSetDefault;

            root.switchingCardName = "";
            root.switchingProfileId = "";
            root._pendingProfileSetDefault = false;

            if (exitCode !== 0) {
                Toaster.toast(
                    Tr.tr("Bluetooth Codec"),
                    Tr.tr("Failed to switch %1 to %2").arg(desc).arg(codec),
                    "headset_off",
                    Toast.Error
                );
                root.refresh();
                return;
            }

            // Confirmed by pactl exit code 0: update local card state and re-sync
            for (let i = 0; i < root.cards.length; i++) {
                if (root.cards[i].name === cardName) {
                    root.cards[i].activeProfile = profileId;
                    root.cards[i].activeCodecName = codec;
                    break;
                }
            }
            root.cards = [...root.cards];

            if (!silent) {
                Toaster.toast(
                    Tr.tr("Bluetooth Codec"),
                    Tr.tr("%1: switched to %2").arg(desc).arg(codec),
                    "headphones",
                    Toast.Success
                );
            }

            if (setDefault && addr)
                root.useAddressAsAudioOutput(addr);

            root.scheduleRefresh();
        }
    }

    Process {
        id: setDefaultSinkProc
        onExited: root.scheduleRefresh()
    }

    Process {
        id: pactlProc
        command: ["pactl", "--format=json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.parseCards(data);
                } catch (e) {
                    console.warn("BluetoothAudio JSON parse error:", e);
                }
            }
        }
    }

    Component.onCompleted: {
        root.refresh();
    }
}
