// Darwinism App Nap controller: watches active/visible windows and invokes
// `darwinism-app-nap` so idle background apps are gently throttled via cgroups
// v2 while keeping audio playback and push notifications responsive.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Item {
    id: appNap

    required property var settings

    readonly property bool enabled: settings.config.energy?.app_nap ?? true
    readonly property var excludeList: settings.config.energy?.app_nap_exclude ?? []
    readonly property int graceSeconds: settings.config.energy?.app_nap_grace_seconds ?? 20

    function activeAppIds() {
        const seen = {}
        const ids = []
        const add = id => {
            const s = String(id ?? "").trim()
            if (s !== "" && !seen[s]) {
                seen[s] = true
                ids.push(s)
            }
        }
        const active = ToplevelManager.activeToplevel
        if (active)
            add(active.appId)
        for (const w of ToplevelManager.toplevels.values) {
            if (w.activated && !w.minimized)
                add(w.appId)
        }
        return ids.join(",")
    }

    property bool pendingSync: false

    function sync(wakeOnly) {
        if (runner.running) {
            pendingSync = true
            return
        }
        pendingSync = false
        if (wakeOnly || !enabled) {
            runner.command = ["darwinism-app-nap", "--wake-all"]
        } else {
            const ex = Array.isArray(excludeList) ? excludeList.join(",") : ""
            runner.command = [
                "darwinism-app-nap",
                "--active", activeAppIds(),
                "--exclude", ex,
                "--grace", String(graceSeconds)
            ]
        }
        runner.running = true
    }

    Process {
        id: runner
        onExited: {
            if (appNap.pendingSync)
                appNap.sync(!appNap.enabled)
        }
    }

    Timer {
        id: pollTimer
        interval: 10000
        running: appNap.enabled
        repeat: true
        onTriggered: appNap.sync(false)
    }

    // Wake immediately when focus changes or a window unminimizes.
    Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() {
            if (appNap.enabled)
                appNap.sync(false)
        }
    }

    onEnabledChanged: sync(!enabled)
    Component.onDestruction: Quickshell.execDetached(["darwinism-app-nap", "--wake-all"])
}
