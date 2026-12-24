// The desktop shell: everything on the desktop that is not a window. Run by
// Quickshell; DESKTOP_SHELL_SETTINGS names the JSON settings file written
// by src/session/make_shell_config.py.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Shell.Native

ShellRoot {
    id: shell

    FileView {
        id: settingsFile
        path: Quickshell.env("DESKTOP_SHELL_SETTINGS")
        // Every component needs the settings from its first moment.
        blockLoading: true
    }

    readonly property var settings: JSON.parse(settingsFile.text())


    // The screen for the panel, dock and overlays: [display] main_screen, else
    // the first one.
    readonly property var mainScreen: {
        // The settings' Display pane may change it while the shell runs.
        const wanted = userChoices.value("display", "main_screen")
        const screens = Quickshell.screens
        return screens.find(screen => screen.name === wanted) ?? screens[0] ?? null
    }
    property var dockScreen: mainScreen
    onMainScreenChanged: dockScreen = mainScreen

    readonly property string focusedScreenName: {
        const active = ToplevelManager.activeToplevel
        if (active && active.screens && active.screens.length > 0) {
            return active.screens[0].name
        }
        return mainScreen ? mainScreen.name : ""
    }

    // X11 programs, games above all, take the main screen for their own.
    MainScreen {
        name: shell.mainScreen ? shell.mainScreen.name : ""
    }

    Variants {
        id: desktopVariants
        readonly property var rootSounds: sounds
        model: Quickshell.screens
        DesktopBackground {
            required property var modelData
            screen: modelData
            settings: shell.settings
            fill: shell.desktopFill
            onPictureFailed: shell.unreadablePicture = shell.chosenPicture
            showsFiles: modelData === shell.mainScreen
            concealed: dashboard.active
            // (Not named `userChoices` there, which would shadow this id.)
            choices: userChoices
            sounds: desktopVariants.rootSounds
        }
    }

    // [desktop] picture: a full path, or a path inside the theme; empty for the
    // theme's background.
    readonly property string chosenPicture: userChoices.value("desktop", "picture") ?? ""
    // The desktop's name in the panel while no window is active; Settings,
    // Desktop changes it while the session runs.
    readonly property string desktopName: userChoices.value("desktop_menus", "name") ?? ""
    // A chosen picture that failed to load; the theme's background is shown.
    property string unreadablePicture: ""
    readonly property var desktopFill: {
        if (chosenPicture === "" || chosenPicture === unreadablePicture) {
            return settings.theme.desktop.background
        }
        return { image: chosenPicture, fit: "cover" }
    }

    // Global menus. The registrar's name must be owned before applications
    // start, or they keep their menu bars in their windows.
    MenuRegistrar {}

    ActiveWindow {
        id: activeWindow
    }

    ApplicationMenu {
        id: applicationMenu
        service: activeWindow.menuService !== ""
            ? activeWindow.menuService
            : (ToplevelManager.activeToplevel === null ? "org.darwinism.Finder" : "")
        path: activeWindow.menuPath !== ""
            ? activeWindow.menuPath
            : (ToplevelManager.activeToplevel === null ? "/org/darwinism/Finder/DesktopMenu" : "")
    }

    ConfirmDialog {
        screen: shell.mainScreen
        id: confirmDialog
        settings: shell.settings
        onRequestChanged: {
            if (request !== null) {
                sounds.play("dialog-question")
            }
        }
    }

    TouchIdDialog {
        screen: shell.mainScreen
        id: touchIdDialog
        settings: shell.settings
        onRequestChanged: {
            if (request !== null) {
                sounds.play("dialog-question")
            }
        }
    }

    ForceQuitDialog {
        screen: shell.mainScreen
        id: forceQuitDialog
        settings: shell.settings
        choices: userChoices
    }

    Banners {
        id: banners
        screen: shell.mainScreen
        settings: shell.settings
        choices: userChoices
        sounds: sounds
        onMinimizedWindowWanted: window => dock.bringBack(window)
    }

    readonly property bool searchOpen: searchBox.open

    WindowOverview {
        id: windowOverview
        screen: shell.mainScreen
        settings: shell.settings
        desktopFill: shell.desktopFill
        userChoices: userChoices
    }

    Dashboard {
        id: dashboard
        screen: shell.mainScreen
        settings: shell.settings
        desktopFill: shell.desktopFill
        choices: userChoices
    }

    ProgramSwitcher {
        id: programSwitcher
        screen: shell.mainScreen
        settings: shell.settings
        choices: userChoices
        onMinimizedChosen: window => dock.bringBack(window)
    }

    Search {
        id: searchBox
        screen: shell.mainScreen
        settings: shell.settings
        choices: userChoices
    }

    NotificationList {
        id: notificationList
        screen: shell.mainScreen
        settings: shell.settings
        banners: banners
        classic: classic
        choices: userChoices
    }

    // Click outside the Notification Center sidebar to dismiss it.
    PanelWindow {
        screen: shell.mainScreen
        visible: notificationList.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        margins.top: shell.settings.theme.panel?.height ?? 0
        margins.right: notificationList.panelWidth
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "darwinism-notifications-outside"
        WlrLayershell.layer: WlrLayer.Overlay
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: notificationList.open = false
        }
    }

    // Thin right-edge sensor for two-finger trackpad swipe left to pull the
    // sidebar out 1:1.
    PanelWindow {
        screen: shell.mainScreen
        visible: notificationList.isMojaveStyle && !notificationList.open
        anchors {
            top: true
            bottom: true
            right: true
        }
        margins.top: shell.settings.theme.panel?.height ?? 0
        implicitWidth: 6
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "darwinism-notifications-edge"
        WlrLayershell.layer: WlrLayer.Overlay
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: "#01000000"
        }

        WheelHandler {
            enabled: notificationList.isMojaveStyle && !notificationList.open
            onWheel: event => {
                const dx = notificationList.fingerDeltaX(event)
                if (dx === 0) {
                    return
                }
                if (!notificationList.scrubbing) {
                    if (dx >= 0) {
                        return
                    }
                    notificationList.beginScrub(0)
                }
                notificationList.stepScrub(dx)
                if (event.phase === Qt.ScrollEnd) {
                    notificationEdgeScrubQuiet.stop()
                    notificationList.endScrub()
                } else {
                    notificationEdgeScrubQuiet.restart()
                }
                event.accepted = true
            }
        }
    }

    Timer {
        id: notificationEdgeScrubQuiet
        interval: 120
        onTriggered: notificationList.endScrub()
    }

    Classic {
        id: classic
        userChoices: userChoices
        settings: shell.settings
        shell: shell
        screen: shell.mainScreen
    }

    UserChoices {
        id: userChoices
        settings: shell.settings
    }

    Extensions {
        id: extensions
        settings: shell.settings
        userChoices: userChoices
        shell: shell
        screen: shell.mainScreen
    }

    Sounds {
        id: sounds
        settings: shell.settings
        choices: userChoices
    }

    OutputVolume {
        id: outputVolume
        sounds: sounds
        playsFeedback: userChoices.value("sounds", "volume_feedback") ?? true
        onChangedHere: volumeDisplay.show()
    }

    Backlight {
        id: backlight
        onChanged: level => volumeDisplay.showBrightness(level)
    }

    VolumeDisplay {
        id: volumeDisplay
        screen: shell.mainScreen
        settings: shell.settings
        outputVolume: outputVolume
    }

    Variants {
        id: panelVariants
        readonly property var rootShell: shell
        readonly property var rootApplicationMenu: applicationMenu
        readonly property var rootConfirmDialog: confirmDialog
        readonly property var rootOutputVolume: outputVolume
        readonly property var rootExtensions: extensions
        model: Quickshell.screens
        Panel {
            required property var modelData
            screen: modelData
            settings: panelVariants.rootShell.settings
            applicationMenu: panelVariants.rootApplicationMenu
            confirmDialog: panelVariants.rootConfirmDialog
            outputVolume: panelVariants.rootOutputVolume
            shell: panelVariants.rootShell
            extensions: panelVariants.rootExtensions
            choices: userChoices
            isActiveDisplay: panelVariants.rootShell.focusedScreenName === ""
                ? (modelData === panelVariants.rootShell.mainScreen)
                : (modelData.name === panelVariants.rootShell.focusedScreenName)
            // Out of sight while a full-screen overlay covers the screen.
            concealed: (modelData === panelVariants.rootShell.mainScreen) && (appGrid.open || windowOverview.showing)
        }
    }

    AppGrid {
        screen: shell.mainScreen
        id: appGrid
        settings: shell.settings
        choices: userChoices
        desktopFill: shell.desktopFill
        onDragMoved: (entry, iconSource, screenX, screenY) =>
            dock.dragFromOutside(entry.id, iconSource, screenX, screenY)
        onDragEnded: dock.endDrag()
        onDragGivenUp: dock.giveUpDrag()
        dock: dock
    }

    LockScreen {
        id: lockScreen
        settings: shell.settings
        desktopFill: shell.desktopFill
    }

    Idle {
        choices: userChoices
        lockScreen: lockScreen
    }

    ThemeSchedule {
        settings: shell.settings
        choices: userChoices
        banners: banners
    }

    Authentication {
        settings: shell.settings
        dialog: touchIdDialog
    }

    BluetoothPairing {
        settings: shell.settings
        dialog: confirmDialog
    }

    // For menus that offer to empty it.
    readonly property bool trashIsEmpty: dock.trashIsEmpty

    // [sounds] volume_step, a share of the full loudness.
    readonly property real volumeStep: (settings.config.sounds ?? ({})).volume_step ?? 0.05

    // The pointer is on its way to asking for `action`: what takes a moment
    // to build is built now.
    function prepare(action) {
        if (action === "app_grid") {
            appGrid.warmUp()
        }
    }

    function run(action) {
        if (action === "app_grid") {
            appGrid.toggle()
        } else if (action === "dashboard") {
            dashboard.toggle()
        } else if (action === "volume_up") {
            outputVolume.changeBy(volumeStep)
        } else if (action === "volume_down") {
            outputVolume.changeBy(-volumeStep)
        } else if (action === "volume_mute") {
            outputVolume.toggleMute()
        } else if (action === "brightness_up") {
            backlight.changeBy(1 / 16)
        } else if (action === "brightness_down") {
            backlight.changeBy(-1 / 16)
        } else if (action === "media_play_pause" || action === "media_next" || action === "media_previous") {
            controlMedia(action)
        } else if (action === "lock") {
            lockScreen.lock()
        } else if (action === "notification_list") {
            notificationList.toggle()
        } else if (action === "search") {
            searchBox.toggle()
        } else if (action === "window_overview") {
            windowOverview.toggle()
        } else if (action === "switch_program") {
            programSwitcher.step(1)
        } else if (action === "switch_program_back") {
            programSwitcher.step(-1)
        } else if (action === "empty_trash") {
            dock.emptyTrash()
        } else if (action === "quit_app") {
            quitActiveApp()
        } else if (action === "force_quit") {
            forceQuitDialog.showDialog()
        } else {
            console.warn("shell: the config asks for an action the shell does not have:", action,
                         "- known: app_grid, volume_up, volume_down, volume_mute, brightness_up, brightness_down,",
                         "media_play_pause, media_next, media_previous, lock, notification_list, search,",
                         "window_overview, switch_program, switch_program_back, empty_trash, quit_app, force_quit")
        }
    }

    function controlMedia(action) {
        const players = Mpris.players.values
        const player = players.find(p => p.isPlaying)
            ?? players.find(p => p.canControl)
            ?? players[0]
            ?? null
        if (player === null) {
            return
        }
        if (action === "media_play_pause" && player.canTogglePlaying) {
            player.togglePlaying()
        } else if (action === "media_next" && player.canGoNext) {
            player.next()
        } else if (action === "media_previous" && player.canGoPrevious) {
            player.previous()
        }
    }

    // Asks every window of the active window's program to close; the
    // program may still ask about unsaved work.
    function quitActiveApp() {
        const active = ToplevelManager.activeToplevel
        if (!active) {
            return
        }
        for (const window of ToplevelManager.toplevels.values) {
            if (window !== active && window.appId !== "" && window.appId === active.appId) {
                window.close()
            }
        }
        active.close()
    }

    // App Nap: gently throttles idle background apps without blocking notifications/audio.
    AppNap {
        settings: shell.settings
    }

    // The compositor's key bindings run `qs ipc call shell run ACTION`.
    IpcHandler {
        target: "shell"
        function run(action: string): void {
            shell.run(action)
        }
    }

    // `darwinism-sound EVENT` runs `qs ipc call sounds play EVENT`.
    IpcHandler {
        target: "sounds"
        function play(event: string): void {
            sounds.play(event)
            // Screenshots may also flash the screen ([screenshot] flash).
            if (event === "screen-capture" && (userChoices.value("screenshot", "flash") ?? false)) {
                screenFlash.flash()
            }
        }
    }

    ScreenFlash {
        id: screenFlash
        screen: shell.mainScreen
        settings: shell.settings
    }

    Component.onCompleted: {
        // Off unless [session] reload_shell_on_change: an update changes these
        // files under a running desktop, which should keep going until next login.
        Quickshell.watchFiles = (settings.config.session ?? ({})).reload_shell_on_change ?? false

        sounds.play("desktop-login")
    }

    Dock {
        id: dock
        screen: shell.dockScreen ?? shell.mainScreen
        settings: shell.settings
        shell: shell
        classic: classic
        choices: userChoices
        sounds: sounds
        banners: banners
        confirmDialog: confirmDialog
        // In front of overlays that reach down behind it.
        raised: appGrid.open || notificationList.showing || windowOverview.showing
    }

    property var pendingDockScreen: null
    Timer {
        id: dockScreenSwap
        interval: Math.max(16, dock.hideMotion.duration_ms ?? 250)
        onTriggered: {
            if (shell.pendingDockScreen !== null) {
                shell.dockScreen = shell.pendingDockScreen
                shell.pendingDockScreen = null
            }
            dock.switchingScreen = false
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            visible: Quickshell.screens.length > 1 && modelData !== (shell.dockScreen ?? shell.mainScreen)
            anchors { left: true; right: true; bottom: true }
            implicitHeight: 2
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "darwinism-dock-edge"
            WlrLayershell.layer: WlrLayer.Overlay
            color: "transparent"
            Rectangle { anchors.fill: parent; color: "#01000000" }
            HoverHandler {
                onHoveredChanged: {
                    if (hovered && shell.dockScreen !== modelData && shell.pendingDockScreen !== modelData) {
                        shell.pendingDockScreen = modelData
                        dock.switchingScreen = true
                        dockScreenSwap.restart()
                    }
                }
            }
        }
    }
}
