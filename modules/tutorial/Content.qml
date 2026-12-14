pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

FocusScope {
    id: root

    required property PersistentProperties visibilities
    property real availableWidth: 0
    property real availableHeight: 0

    readonly property string scriptPath: Paths.toLocalFile(Qt.resolvedUrl("../../scripts/niri-tutorial-config.py"))
    readonly property var keyboard: root.configData?.keyboard ?? null
    readonly property var lessons: root.configData?.lessons ?? []
    readonly property int bindingsCount: root.configData?.bindingsCount ?? 0
    readonly property var lesson: (!root.loading && root.loadError === "" && !root.finished && root.lessonIndex >= 0 && root.lessonIndex < root.lessons.length) ? root.lessons[root.lessonIndex] : null
    readonly property var primaryChord: root.lesson?.primary ?? null
    readonly property var alternateChords: {
        const chords = root.lesson?.chords ?? [];
        return chords.length > 1 ? chords.slice(1) : [];
    }
    readonly property var keyByQtKey: root.keyboard?.keyByQtKey ?? ({})

    readonly property var requiredKeyIds: {
        const map = {};
        const chord = root.primaryChord;
        if (chord) {
            for (const id of (chord.modKeyIds ?? []))
                map[id] = true;
            if (chord.keyId)
                map[chord.keyId] = true;
        }
        return map;
    }
    readonly property real progress: root.lessons.length > 0 ? Math.min(1, (root.lessonIndex + (root.feedback === "correct" ? 1 : 0)) / root.lessons.length) : 0

    readonly property real ui: Tokens.uiScale
    readonly property real sideMargin: Math.round(28 * root.ui)
    readonly property real topMargin: Math.max(Math.round(18 * root.ui), Math.round(root.height * 0.025))
    readonly property real bottomMargin: Math.round(16 * root.ui)
    readonly property real cardWidth: Math.max(Math.round(320 * root.ui), Math.min(Math.round(820 * root.ui), root.width - root.sideMargin * 2))
    readonly property real keyboardMaxWidth: Math.max(Math.round(320 * root.ui), Math.min(Math.round(1120 * root.ui), root.width - root.sideMargin * 2))
    readonly property real keyboardUnit: {
        if (!root.keyboard || !root.keyboard.width || !root.keyboard.height)
            return 0;
        const gap = Math.round(10 * root.ui);
        const activeCardHeight = root.finished ? finishedCard.height : (root.loading || root.loadError !== "" ? 0 : lessonCard.height);
        const availableH = Math.max(Math.round(120 * root.ui), root.height - root.topMargin - activeCardHeight - gap - root.bottomMargin);
        return Math.max(0.1, Math.min(root.keyboardMaxWidth / root.keyboard.width, availableH / root.keyboard.height));
    }
    readonly property color cardColour: Qt.rgba(Colours.palette.m3surface.r, Colours.palette.m3surface.g, Colours.palette.m3surface.b, 0.84)
    readonly property color cardBorderColour: Qt.rgba(Colours.palette.m3outlineVariant.r, Colours.palette.m3outlineVariant.g, Colours.palette.m3outlineVariant.b, 0.7)

    property var configData: null
    property bool loading: true
    property string loadError: ""
    property int lessonIndex: 0
    property int completedCount: 0
    property bool finished: false
    property string feedback: ""
    property string feedbackText: ""
    property var pressedKeyIds: ({})
    property var errorKeyIds: ({})
    property bool advancePending: false
    property int focusAttempts: 0

    readonly property int modifierMask: 0x1E000000

    function focusTutorial(): void {
        const win = root.window;
        if (win && typeof win.requestActivate === "function")
            win.requestActivate();
        root.forceActiveFocus();
    }

    function requestFocusRetry(): void {
        root.focusAttempts = 0;
        focusRetryTimer.restart();
    }

    function handleConfigOutput(text: string): void {
        const raw = text.trim();
        if (!raw)
            return;
        try {
            const parsed = JSON.parse(raw);
            root.configData = parsed;
            if (!parsed.ok) {
                root.loadError = parsed.error || qsTr("Could not read your Niri configuration");
                root.loading = false;
                return;
            }
            root.loadError = "";
            root.lessonIndex = 0;
            root.completedCount = 0;
            root.finished = false;
            root.feedback = "";
            root.feedbackText = "";
            root.pressedKeyIds = ({});
            root.errorKeyIds = ({});
            root.advancePending = false;
            root.loading = false;
            Qt.callLater(root.requestFocusRetry);
        } catch (e) {
            root.loadError = qsTr("Failed to parse tutorial data: %1").arg(String(e));
            root.loading = false;
        }
    }

    function clearFeedback(): void {
        advanceTimer.stop();
        wrongTimer.stop();
        root.advancePending = false;
        root.feedback = "";
        root.feedbackText = "";
        root.errorKeyIds = ({});
    }

    function isModifierKey(key: int): bool {
        return key === Qt.Key_Shift
            || key === Qt.Key_Control
            || key === Qt.Key_Alt
            || key === Qt.Key_Meta
            || key === Qt.Key_Super_L
            || key === Qt.Key_Super_R
            || key === Qt.Key_AltGr;
    }

    function setModifierHighlights(keys: var, mods: int): void {
        for (const id of ["LWIN", "LCTL", "LALT", "LFSH"])
            delete keys[id];
        if (mods & 0x10000000)
            keys["LWIN"] = true;
        if (mods & 0x04000000)
            keys["LCTL"] = true;
        if (mods & 0x08000000)
            keys["LALT"] = true;
        if (mods & 0x02000000)
            keys["LFSH"] = true;
    }

    function setKeyPressed(keyId: string, down: bool): void {
        const next = Object.assign({}, root.pressedKeyIds);
        if (down)
            next[keyId] = true;
        else
            delete next[keyId];
        root.pressedKeyIds = next;
    }

    function modifierLabels(mods: int): var {
        const parts = [];
        if (mods & 0x10000000)
            parts.push("Super");
        if (mods & 0x04000000)
            parts.push("Ctrl");
        if (mods & 0x08000000)
            parts.push("Alt");
        if (mods & 0x02000000)
            parts.push("Shift");
        return parts;
    }

    function keyLabelForEvent(event: var): string {
        const id = root.keyByQtKey[String(event.key)];
        if (id) {
            const keys = root.keyboard?.keys ?? [];
            for (let i = 0; i < keys.length; i++) {
                if (keys[i].id === id)
                    return keys[i].label;
            }
        }
        if (event.text && event.text.length > 0)
            return event.text;
        return qsTr("that key");
    }

    function chordMatches(chord: var, key: int, mods: int): bool {
        if (!chord || chord.modMask !== mods)
            return false;
        const keys = chord.qtKeys ?? [];
        for (let i = 0; i < keys.length; i++) {
            if (keys[i] === key)
                return true;
        }
        return false;
    }

    function findMatchingChord(key: int, mods: int): var {
        const chords = root.lesson?.chords ?? [];
        for (let i = 0; i < chords.length; i++) {
            if (root.chordMatches(chords[i], key, mods))
                return chords[i];
        }
        return null;
    }

    function handleKeyPressed(event: var): void {
        if (!event)
            return;
        if (root.loading || root.loadError !== "")
            return;

        const mods = event.modifiers & root.modifierMask;
        const isMod = root.isModifierKey(event.key);
        const next = Object.assign({}, root.pressedKeyIds);
        root.setModifierHighlights(next, mods);
        const keyId = root.keyByQtKey[String(event.key)] ?? "";
        if (!isMod && keyId)
            next[keyId] = true;
        root.pressedKeyIds = next;

        if (isMod) {
            event.accepted = true;
            return;
        }
        if (event.isAutoRepeat) {
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Escape && mods === 0) {
            root.visibilities.tutorial = false;
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_T && mods === (0x10000000 | 0x04000000)) {
            root.visibilities.tutorial = false;
            event.accepted = true;
            return;
        }

        if (root.finished) {
            event.accepted = true;
            return;
        }
        if (root.advancePending) {
            event.accepted = true;
            return;
        }
        if (mods === 0 && event.key === Qt.Key_Right) {
            root.nextLesson();
            event.accepted = true;
            return;
        }
        if (mods === 0 && event.key === Qt.Key_Left) {
            root.previousLesson();
            event.accepted = true;
            return;
        }
        if (!root.lesson) {
            event.accepted = true;
            return;
        }

        const chord = root.findMatchingChord(event.key, mods);
        if (chord) {
            root.onCorrect(chord);
        } else {
            root.onWrong(event, mods);
        }
        event.accepted = true;
    }

    function handleKeyReleased(event: var): void {
        if (!event)
            return;
        const mods = event.modifiers & root.modifierMask;
        const next = Object.assign({}, root.pressedKeyIds);
        const keyId = root.keyByQtKey[String(event.key)] ?? "";
        if (keyId)
            delete next[keyId];
        root.setModifierHighlights(next, mods);
        root.pressedKeyIds = next;
    }

    function onCorrect(chord: var): void {
        if (root.advancePending)
            return;
        root.advancePending = true;
        root.feedback = "correct";
        root.feedbackText = qsTr("Correct — %1").arg(chord.displayText);
        root.errorKeyIds = ({});
        root.completedCount = Math.max(root.completedCount, root.lessonIndex + 1);
        advanceTimer.restart();
    }

    function onWrong(event: var, mods: int): void {
        const parts = root.modifierLabels(mods);
        parts.push(root.keyLabelForEvent(event));
        const target = root.primaryChord?.displayText ?? "";
        root.feedback = "wrong";
        root.feedbackText = target.length > 0
            ? qsTr("Not quite: %1 — press %2").arg(parts.join(" + ")).arg(target)
            : qsTr("Not quite: %1").arg(parts.join(" + "));
        const errors = {};
        root.setModifierHighlights(errors, mods);
        const keyId = root.keyByQtKey[String(event.key)] ?? "";
        if (keyId)
            errors[keyId] = true;
        root.errorKeyIds = errors;
        wrongTimer.restart();
    }

    function nextLesson(): void {
        root.clearFeedback();
        root.pressedKeyIds = ({});
        if (root.lessonIndex + 1 >= root.lessons.length) {
            root.finished = true;
            root.completedCount = root.lessons.length;
            return;
        }
        root.completedCount = Math.max(root.completedCount, root.lessonIndex + 1);
        root.lessonIndex += 1;
    }

    function previousLesson(): void {
        root.clearFeedback();
        root.pressedKeyIds = ({});
        if (root.finished) {
            root.finished = false;
            root.lessonIndex = Math.max(0, root.lessons.length - 1);
            return;
        }
        if (root.lessonIndex > 0) {
            root.lessonIndex -= 1;
            root.completedCount = Math.min(root.completedCount, root.lessonIndex);
        }
    }

    function restartTutorial(): void {
        root.clearFeedback();
        root.pressedKeyIds = ({});
        root.lessonIndex = 0;
        root.completedCount = 0;
        root.finished = false;
        Qt.callLater(root.requestFocusRetry);
    }

    width: root.availableWidth
    height: root.availableHeight
    focus: true

    Keys.onPressed: event => root.handleKeyPressed(event)
    Keys.onReleased: event => root.handleKeyReleased(event)

    Component.onCompleted: {
        root.focusTutorial();
        root.requestFocusRetry();
        configProc.running = true;
    }

    Component.onDestruction: {
        if (configProc.running)
            configProc.running = false;
        focusRetryTimer.stop();
        advanceTimer.stop();
        wrongTimer.stop();
    }

    Connections {
        function onTutorialChanged(): void {
            if (root.visibilities?.tutorial) {
                root.focusTutorial();
                root.requestFocusRetry();
            }
        }

        target: root.visibilities
    }

    Timer {
        id: focusRetryTimer

        interval: 60
        repeat: true

        onTriggered: {
            if (root.activeFocus || root.focusAttempts >= 6) {
                running = false;
                return;
            }
            root.focusAttempts += 1;
            root.focusTutorial();
        }
    }

    Timer {
        id: advanceTimer

        interval: 650
        repeat: false

        onTriggered: root.nextLesson()
    }

    Timer {
        id: wrongTimer

        interval: 650
        repeat: false

        onTriggered: {
            if (root.feedback === "wrong") {
                root.feedback = "";
                root.feedbackText = "";
                root.errorKeyIds = ({});
            }
        }
    }

    Timer {
        id: emptyOutputTimer

        interval: 700
        repeat: false

        onTriggered: {
            if (root.loading) {
                root.loadError = qsTr("The tutorial config script produced no output.");
                root.loading = false;
            }
        }
    }

    Process {
        id: configProc

        command: ["python3", root.scriptPath]

        stdout: StdioCollector {
            onStreamFinished: root.handleConfigOutput(text)
        }

        stderr: StdioCollector {
            id: configStderr

            onStreamFinished: {
                if (text.trim())
                    console.warn("[tutorial] config script stderr:", text.trim());
            }
        }

        onExited: (code, status) => {
            if (code !== 0 && root.loading) {
                root.loadError = qsTr("Could not read Niri config (exit code %1): %2").arg(code).arg(configStderr.text.trim());
                root.loading = false;
            } else if (root.loading) {
                emptyOutputTimer.restart();
            }
        }
    }

    // Keyboard stays visible on the finished card too: transparent keycaps let
    // the desktop show through while the lesson card sits above them.
    Keyboard {
        id: keyboardView

        anchors.horizontalCenter: root.horizontalCenter
        anchors.bottom: root.bottom
        anchors.bottomMargin: root.bottomMargin
        width: (root.keyboard?.width ?? 18.2) * root.keyboardUnit
        height: (root.keyboard?.height ?? 6.7) * root.keyboardUnit
        visible: root.keyboard !== null && !root.loading && root.loadError === "" && root.keyboardUnit > 0
        keyboard: root.keyboard
        requiredKeyIds: root.requiredKeyIds
        pressedKeyIds: root.pressedKeyIds
        errorKeyIds: root.errorKeyIds
    }

    // Loading state
    ColumnLayout {
        anchors.centerIn: root
        visible: root.loading
        spacing: Tokens.spacing.small

        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            text: "school"
            fontStyle: Tokens.font.icon.extraLarge
            color: Colours.palette.m3primary
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Reading your Niri config and keymap…")
            font: Tokens.font.title.medium
            color: Colours.palette.m3onSurface
        }
    }

    // Error state
    Rectangle {
        id: errorCard

        anchors.horizontalCenter: root.horizontalCenter
        y: root.topMargin
        width: root.cardWidth
        height: errorColumn.implicitHeight + Tokens.padding.large * 2
        visible: !root.loading && root.loadError !== ""
        radius: Tokens.rounding.large
        color: root.cardColour
        border.width: 1
        border.color: root.cardBorderColour

        ColumnLayout {
            id: errorColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "error"
                    fontStyle: Tokens.font.icon.large
                    color: Colours.palette.m3error
                }

                StyledText {
                    Layout.fillWidth: true
                    text: qsTr("Could not load the tutorial")
                    font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                IconButton {
                    icon: "close"
                    type: IconButton.Tonal
                    onClicked: root.visibilities.tutorial = false
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.loadError
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.Wrap
            }
        }
    }

    // Lesson card
    Rectangle {
        id: lessonCard

        x: Math.round((root.width - width) / 2)
        y: root.topMargin
        width: root.cardWidth
        height: lessonColumn.implicitHeight + Tokens.padding.large * 2
        visible: !root.loading && root.loadError === "" && !root.finished && root.lesson !== null
        radius: Tokens.rounding.large
        color: root.cardColour
        border.width: 1
        border.color: root.cardBorderColour

        ColumnLayout {
            id: lessonColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.small

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                Rectangle {
                    implicitWidth: Math.round(42 * root.ui)
                    implicitHeight: Math.round(42 * root.ui)
                    radius: Tokens.rounding.medium
                    color: Colours.tPalette.m3primaryContainer

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "school"
                        fontStyle: Tokens.font.icon.medium
                        color: Colours.palette.m3primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Niri & Caelestia Tutorial")
                        font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
                        color: Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Live config · %1 · %2 binds")
                            .arg(root.keyboard?.display ?? "us")
                            .arg(root.bindingsCount)
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                StyledText {
                    text: `${Math.min(root.lessonIndex + 1, Math.max(1, root.lessons.length))} / ${Math.max(1, root.lessons.length)}`
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant
                }

                IconButton {
                    icon: "close"
                    type: IconButton.Tonal
                    onClicked: root.visibilities.tutorial = false
                }
            }

            // Progress bar
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(3, Math.round(4 * root.ui))
                radius: height / 2
                color: Qt.rgba(Colours.palette.m3surfaceContainerHighest.r, Colours.palette.m3surfaceContainerHighest.g, Colours.palette.m3surfaceContainerHighest.b, 0.9)

                Rectangle {
                    width: parent.width * root.progress
                    height: parent.height
                    radius: parent.radius
                    color: Colours.palette.m3primary
                }
            }

            // Lesson heading
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.extraSmall
                spacing: 2

                StyledText {
                    text: (root.lesson?.category ?? "").toUpperCase()
                    font: Tokens.font.label.builders.small.weight(Font.Bold).build()
                    color: Colours.palette.m3primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.lesson?.title ?? ""
                    font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                    color: Colours.palette.m3onSurface
                    wrapMode: Text.Wrap
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.lesson?.instruction ?? ""
                font: Tokens.font.body.medium
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.Wrap
            }

            // Required chord
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.extraSmall
                spacing: Tokens.spacing.small

                StyledText {
                    Layout.alignment: Qt.AlignVCenter
                    text: qsTr("Press")
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant
                }

                ChordBadge {
                    Layout.alignment: Qt.AlignVCenter
                    chord: root.primaryChord
                    emphasized: true
                }
            }

            // Alternate configured chords for the same action
            Flow {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small
                visible: root.alternateChords.length > 0

                Repeater {
                    model: root.alternateChords

                    Row {
                        required property var modelData

                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("or")
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        ChordBadge {
                            chord: modelData
                            compact: true
                        }
                    }
                }
            }

            // Tip
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.extraSmall
                spacing: Tokens.spacing.small
                visible: (root.lesson?.tip ?? "") !== ""

                MaterialIcon {
                    Layout.alignment: Qt.AlignTop
                    text: "lightbulb"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3tertiary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.lesson?.tip ?? ""
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }
            }

            // Feedback / navigation hint
            RowLayout {
                Layout.fillWidth: true
                Layout.minimumHeight: Math.round(24 * root.ui)
                spacing: Tokens.spacing.small

                MaterialIcon {
                    visible: root.feedback !== ""
                    text: root.feedback === "correct" ? "check_circle" : "error"
                    fontStyle: Tokens.font.icon.small
                    color: root.feedback === "correct" ? Colours.palette.m3success : Colours.palette.m3error
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.feedbackText !== "" ? root.feedbackText : qsTr("Use your real keys — mismatches just show a hint. Esc closes.")
                    font: Tokens.font.body.small
                    color: root.feedback === "correct" ? Colours.palette.m3success : root.feedback === "wrong" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }
            }

            // Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                TextButton {
                    text: qsTr("Back")
                    type: TextButton.Tonal
                    disabled: root.lessonIndex <= 0
                    onClicked: {
                        root.previousLesson();
                        root.focusTutorial();
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                TextButton {
                    text: root.lessonIndex + 1 >= root.lessons.length ? qsTr("Finish") : qsTr("Next")
                    type: TextButton.Filled
                    onClicked: {
                        root.nextLesson();
                        root.focusTutorial();
                    }
                }
            }
        }
    }

    // Finished card
    Rectangle {
        id: finishedCard

        x: Math.round((root.width - width) / 2)
        y: root.topMargin
        width: root.cardWidth
        height: finishedColumn.implicitHeight + Tokens.padding.large * 2
        visible: !root.loading && root.loadError === "" && root.finished
        radius: Tokens.rounding.large
        color: root.cardColour
        border.width: 1
        border.color: root.cardBorderColour

        ColumnLayout {
            id: finishedColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                Rectangle {
                    implicitWidth: Math.round(46 * root.ui)
                    implicitHeight: Math.round(46 * root.ui)
                    radius: Tokens.rounding.medium
                    color: Qt.rgba(Colours.palette.m3success.r, Colours.palette.m3success.g, Colours.palette.m3success.b, 0.24)

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "check_circle"
                        fontStyle: Tokens.font.icon.medium
                        color: Colours.palette.m3success
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Tutorial complete")
                        font: Tokens.font.title.builders.large.weight(Font.Bold).build()
                        color: Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("You practiced %1 shortcuts from your Niri config (%2).").arg(root.lessons.length).arg(root.keyboard?.display ?? "us")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                    }
                }

                IconButton {
                    icon: "close"
                    type: IconButton.Tonal
                    onClicked: root.visibilities.tutorial = false
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(3, Math.round(4 * root.ui))
                radius: height / 2
                color: Colours.palette.m3primary
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                TextButton {
                    text: qsTr("Practice again")
                    type: TextButton.Tonal
                    onClicked: {
                        root.restartTutorial();
                        root.focusTutorial();
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                TextButton {
                    text: qsTr("Close")
                    type: TextButton.Filled
                    onClicked: root.visibilities.tutorial = false
                }
            }
        }
    }
}
