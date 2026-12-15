pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

Singleton {
    id: root

    property var sources: []
    property var events: []
    property bool reminders: false
    property bool indicator: false
    property bool futureDates: true
    property string error: ""
    signal added()

    property var views: []
    property var pending: []
    property var current: null
    readonly property bool busy: current !== null
    readonly property string today: Qt.formatDate(clock.date, "yyyy-MM-dd")
    readonly property string monthKey: [...new Set([today.slice(0, 7), ...views.map(view => Qt.formatDate(view.currentDate, "yyyy-MM"))])].sort().join(",")
    readonly property var nextEvent: indicator ? events.find(e => !e.allDay && e.start >= clock.date.getTime()) ?? null : null

    function message(code: string): string {
        switch (code) {
        case "": return "";
        case "invalid": return Tr.tr("Choose an ICS file or enter an HTTPS or webcal subscription link.");
        case "duplicate": return Tr.tr("This calendar has already been added.");
        case "missing": return Tr.tr("Calendar not found.");
        case "file": return Tr.tr("Cannot read the calendar file.");
        case "network": return Tr.tr("Cannot download calendar. Check the link and connection.");
        case "size": return Tr.tr("Calendar file is too large.");
        case "format": return Tr.tr("Invalid or overly complex ICS calendar.");
        case "storage": return Tr.tr("Cannot access private calendar storage.");
        case "dependencies": return Tr.tr("Calendar support needs the Python calendar dependencies. See the installation guide.");
        default: return Tr.tr("Calendar sync failed.");
        }
    }

    function request(payload: var): void {
        pending.push(payload);
        runNext();
    }

    function runNext(): void {
        if (busy || !pending.length)
            return;
        current = pending.shift();
        if (current.action !== "load" && current.action !== "refresh")
            error = "";
        current.months = monthKey.split(",");
        worker.running = true;
    }

    function finish(result: var): void {
        if (result.error)
            error = message(result.error);
        if (result.sources) {
            sources = result.sources;
            const byId = new Map(sources.map(s => [s.id, s]));
            for (const event of result.events)
                event.calendar = byId.get(event.sourceId);
            events = result.events;
            indicator = result.indicator;
            futureDates = result.futureDates;
            reminders = result.reminders;
        }
        if (current.action === "add" && !result.error)
            added();
        if (current.initial && sources.some(s => s.enabled))
            pending.push({action: "refresh"});
        current = null;
        Qt.callLater(runNext);
    }

    function forDay(date: date): var {
        const start = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
        const end = new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1).getTime();
        return events.filter(e => e.start < end && (e.end > start || e.start >= start));
    }

    function timeLabel(ms: double): string {
        return Qt.formatTime(new Date(ms), Units.twelveHourClock ? "h:mm AP" : "HH:mm");
    }

    Component.onCompleted: request({action: "load", initial: true})
    onMonthKeyChanged: {
        if (sources.length)
            browse.restart();
    }
    onTodayChanged: {
        if (sources.length)
            browse.restart();
    }

    Timer {
        id: browse
        interval: 150
        onTriggered: root.request({action: "load"})
    }

    Timer {
        interval: 15 * 60 * 1000
        running: root.sources.some(s => s.enabled)
        repeat: true
        onTriggered: root.request({action: "refresh"})
    }

    Variants {
        model: root.sources.filter(s => s.local && s.enabled).map(s => s.path)
        delegate: FileView {
            required property string modelData
            path: modelData
            preload: false
            watchChanges: true
            onFileChanged: {
                const source = root.sources.find(s => s.path === modelData);
                if (source)
                    root.request({action: "refresh", id: source.id});
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
        onDateChanged: {
            if (!root.reminders)
                return;
            const target = Math.floor(date.getTime() / 60000) + 10;
            for (const event of root.events) {
                if (!event.allDay && Math.floor(event.start / 60000) === target)
                    Quickshell.execDetached(["notify-send", "-a", Tr.tr("Calendar"), "-i", "x-office-calendar", "--", event.title || Tr.tr("Untitled event"), Tr.tr("Starts in 10 minutes")]);
            }
        }
    }

    Process {
        id: worker
        command: ["/usr/bin/python3", "-I", Quickshell.shellPath("scripts/calendar_sync.py")]
        stdinEnabled: true
        onStarted: write(JSON.stringify(root.current) + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                let result;
                try {
                    result = JSON.parse(text);
                } catch (_) {
                    result = {error: "sync"};
                }
                root.finish(result);
            }
        }
    }
}
