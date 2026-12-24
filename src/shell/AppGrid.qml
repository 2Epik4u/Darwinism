// The application grid: every installed application as an icon with its
// name, in pages that cover the whole screen, with drag-to-reorder and
// Launchpad-style folders. Typing narrows the icons; a touchpad, a drag, the
// wheel, the arrow keys or the page dots turn pages.
// Looks are the theme's [app_grid], [animation.app_grid] and
// [animation.app_grid_page] (docs/themes/, "Application grid").

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "ApplicationMatch.js" as ApplicationMatch
import "ApplicationName.js" as ApplicationName
import "StartProgram.js" as StartProgram
import "ThemeValues.js" as ThemeValues

PanelWindow {
    id: grid

    IconSource {
        id: themeIcons
        choices: grid.choices
    }

    // The shell's UserChoices, for the icon the user chose for an
    // application and the Launchpad layout; null if there is none to ask.
    property var choices: null

    function iconFor(entry) {
        return themeIcons.forEntry(entry, "application-x-executable")
    }

    // The settings object written by src/session/make_shell_config.py.
    required property var settings
    property var desktopFill: settings.theme.desktop.background

    readonly property var theme: settings.theme
    readonly property var looks: theme.app_grid ?? ({})
    readonly property var folderLooks: looks.folder ?? ({})
    readonly property var searchLooks: looks.search ?? ({})
    readonly property var dotLooks: looks.page_dots ?? ({})
    readonly property string themeDirectory: settings.theme_directory
    readonly property bool isSeaLion: themeDirectory.toLowerCase().includes("sea-lion")
    readonly property bool isDark: themeDirectory.toLowerCase().includes("-dark") || (theme.theme?.dark ?? false)

    // { kind: "none" | "fade" | "zoom", duration_ms, close_duration_ms }.
    readonly property var motion: (theme.animation ?? ({})).app_grid ?? ({ kind: "none" })
    readonly property real awayScale: 1.1
    readonly property int openDuration: motion.kind === "none" ? 0 : (motion.duration_ms ?? 150)
    readonly property int closeDuration: motion.kind === "none" ? 0
                                         : (motion.close_duration_ms ?? openDuration)

    // { kind: "none" | "slide", duration_ms, curve }.
    readonly property var pageMotion: (theme.animation ?? ({})).app_grid_page ?? ({ kind: "none" })

    property bool open: false
    property bool searchEngaged: false
    readonly property bool showSearchBar: grid.choices.value("app_grid", "show_search") ?? true
    readonly property bool linenFolders: grid.choices.value("app_grid", "linen_folders") ?? false
    readonly property string linenFolderTile: {
        const td = grid.themeDirectory
        return td !== "" && !td.endsWith("/plain") ? "file://" + td + "/app-assets/classic-images/linen.png" : ""
    }

    // The shell's dock, for "Keep in Dock" in a program's menu; may be null.
    property var dock: null

    // An application's icon is being dragged (the dock listens, to take it
    // in). `dragGivenUp` means the grid was closed under the drag.
    signal dragMoved(var entry, string iconSource, real screenX, real screenY)
    signal dragEnded()
    signal dragGivenUp()

    // Drag state: either dragging to the dock (`draggingToDock`) or reordering /
    // creating a folder inside the grid (`draggedItemId`).
    property string draggedItemId: ""
    readonly property var draggedItem: draggedItemId !== ""
        ? (gridItems.find(it => it.id === draggedItemId) ?? null)
        : null
    property bool draggingToDock: false
    property real dragPointerX: 0
    property real dragPointerY: 0
    property string dropAction: ""      // "", "move", "folder"
    property int dropTargetIndex: -1    // index in gridItems (for "folder") or insertion slot (for "move")
    readonly property var draggedEntry: draggedItem !== null && draggedItem.type === "app" ? draggedItem.entry : null
    readonly property int draggedPage: {
        if (draggedItemId === "") {
            return -1
        }
        const idx = gridItems.findIndex(it => it.id === draggedItemId)
        return idx >= 0 ? Math.floor(idx / perPage) : -1
    }

    // Currently open Launchpad folder ID ("" for none).
    property string openFolderId: ""
    readonly property int openFolderIndex: openFolderId !== ""
        ? gridItems.findIndex(it => it.type === "folder" && it.id === openFolderId)
        : -1
    readonly property var openFolder: openFolderIndex >= 0 ? gridItems[openFolderIndex] : null
    readonly property int openFolderLocalIdx: openFolderIndex >= 0 ? (openFolderIndex % perPage) : -1
    readonly property int openFolderRow: openFolderLocalIdx >= 0 ? Math.floor(openFolderLocalIdx / columns) : 0
    readonly property int openFolderCol: openFolderLocalIdx >= 0 ? (openFolderLocalIdx % columns) : 0
    readonly property real openFolderIconX: cellXForColumn(openFolderCol) + scaledColumnPitch / 2
    readonly property real openFolderIconY: cellYForRow(openFolderRow) + scaledIconSize / 2
    property int lastFolderRow: 0
    property real lastFolderIconX: width / 2
    property real lastFolderIconY: height / 2
    onOpenFolderChanged: {
        if (openFolder === null && openFolderId !== "") {
            openFolderId = ""
        }
    }

    // Folder-internal drag state.
    property var folderDraggedEntry: null
    property real folderDragX: 0
    property real folderDragY: 0
    property bool folderDragOutside: false
    property int folderDropIndex: -1

    function toggle() {
        if (open) {
            close()
        } else {
            searchField.text = ""
            searchEngaged = false
            openFolderId = ""
            jumpToPage(0)
            open = true
        }
    }

    function clearDragState(giveUpDock) {
        edgeTurnTimer.stop()
        if (draggingToDock && giveUpDock) {
            dragGivenUp()
        }
        draggedItemId = ""
        draggingToDock = false
        dropAction = ""
        dropTargetIndex = -1
        folderDraggedEntry = null
        folderDragOutside = false
        folderDropIndex = -1
    }

    function finishGridDrag() {
        if (draggedItemId === "") {
            return
        }
        const itemId = draggedItemId
        const toDock = draggingToDock
        const action = dropAction
        const targetIdx = dropTargetIndex
        clearDragState(false)
        if (toDock) {
            dragEnded()
            return
        }
        const draggedIdx = gridItems.findIndex(it => it.id === itemId)
        if (!isSearching && draggedIdx >= 0) {
            if (action === "folder" && targetIdx >= 0) {
                applyFolderDrop(draggedIdx, targetIdx)
            } else if (action === "move" && targetIdx >= 0) {
                applyMoveItem(draggedIdx, targetIdx)
            }
        }
    }

    function finishFolderDrag() {
        if (folderDraggedEntry === null) {
            return
        }
        const entry = folderDraggedEntry
        const fid = openFolder?.id ?? ""
        const out = folderDragOutside
        const dropIdx = folderDropIndex
        const fromIdx = openFolder ? openFolder.appIds.indexOf(entry.id) : -1
        folderDraggedEntry = null
        folderDragOutside = false
        folderDropIndex = -1
        if (fid !== "") {
            if (out) {
                removeFromFolder(fid, entry.id)
            } else if (fromIdx >= 0 && dropIdx >= 0 && dropIdx !== fromIdx) {
                reorderInFolder(fid, fromIdx, dropIdx)
            }
        }
    }

    function close() {
        clearDragState(true)
        openFolderId = ""
        programMenu.open = false
        open = false
    }

    readonly property bool showing: open || content.opacity > 0
    visible: awake && keepShown.canShow
    KeepShown {
        id: keepShown
        target: grid
    }
    mask: Region {
        item: grid.showing ? content : null
    }

    readonly property bool awake: showing || keptAwake
    property bool keptAwake: false
    function warmUp() {
        keptAwake = true
        staysAwake.restart()
    }
    Timer {
        id: staysAwake
        interval: 60000
        onTriggered: grid.keptAwake = false
    }

    readonly property int holdLongestMs: 150
    property int iconsWaiting: 0
    readonly property bool contentReady: (backdrop.item?.ready ?? false) && iconsWaiting <= 0
    property bool holdingBack: false
    Timer {
        id: holdLimit
        interval: grid.holdLongestMs
        onTriggered: grid.holdingBack = false
    }

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"

    // --- Visible entries, persistent ordering, and folders --------------------

    readonly property var visibleEntryMap: {
        const map = {}
        const hidden = grid.choices?.value("app_grid", "hidden") ?? []
        for (const entry of DesktopEntries.applications.values) {
            if (!entry.noDisplay && !hidden.includes(entry.id)) {
                map[entry.id] = entry
            }
        }
        return map
    }

    readonly property var applications: {
        const wanted = searchField.text.trim().toLowerCase()
        const list = []
        const map = visibleEntryMap
        for (const id of Object.keys(map)) {
            const entry = map[id]
            let strength = 0
            if (wanted !== "") {
                strength = ApplicationMatch.strength(entry, wanted, grid.choices)
                if (strength === 0) {
                    continue
                }
            }
            list.push({ entry: entry, strength: strength })
        }
        list.sort((first, second) => second.strength - first.strength
                                     || ApplicationName.of(first.entry, grid.choices)
                                            .localeCompare(ApplicationName.of(second.entry, grid.choices)))
        return list.map(found => found.entry)
    }

    readonly property bool isSearching: searchField.text.trim() !== ""

    // Reconciles saved layout from choices ("app_grid", "layout") with currently
    // installed & unhidden desktop entries.
    readonly property var arrangedItems: {
        const map = visibleEntryMap
        const saved = grid.choices?.value("app_grid", "layout")
        const seen = {}
        const items = []

        if (Array.isArray(saved)) {
            for (const raw of saved) {
                if (!raw || typeof raw !== "object") {
                    continue
                }
                if (raw.type === "app") {
                    const entry = map[raw.id]
                    if (entry !== undefined && !seen[raw.id]) {
                        seen[raw.id] = true
                        items.push({ type: "app", id: raw.id, entry: entry })
                    }
                } else if (raw.type === "folder" && Array.isArray(raw.apps)) {
                    const entries = []
                    const appIds = []
                    for (const appId of raw.apps) {
                        const entry = map[appId]
                        if (entry !== undefined && !seen[appId]) {
                            seen[appId] = true
                            entries.push(entry)
                            appIds.push(appId)
                        }
                    }
                    if (entries.length >= 2) {
                        items.push({
                            type: "folder",
                            id: raw.id || ("folder-" + items.length),
                            name: raw.name || "Folder",
                            entries: entries,
                            appIds: appIds
                        })
                    } else if (entries.length === 1) {
                        items.push({ type: "app", id: appIds[0], entry: entries[0] })
                    }
                }
            }
        }

        const remaining = []
        for (const id of Object.keys(map)) {
            if (!seen[id]) {
                remaining.push(map[id])
            }
        }
        remaining.sort((a, b) => ApplicationName.of(a, grid.choices)
            .localeCompare(ApplicationName.of(b, grid.choices)))
        for (const entry of remaining) {
            items.push({ type: "app", id: entry.id, entry: entry })
        }
        return items
    }

    readonly property var gridItems: isSearching
        ? applications.map(entry => ({ type: "app", id: entry.id, entry: entry }))
        : arrangedItems

    function saveLayout(items) {
        if (!grid.choices) {
            return
        }
        const serialized = []
        for (const item of items) {
            if (item.type === "app") {
                serialized.push({ type: "app", id: item.id })
            } else if (item.type === "folder" && item.appIds.length >= 2) {
                serialized.push({
                    type: "folder",
                    id: item.id,
                    name: item.name,
                    apps: item.appIds
                })
            } else if (item.type === "folder" && item.appIds.length === 1) {
                serialized.push({ type: "app", id: item.appIds[0] })
            }
        }
        grid.choices.set("app_grid", "layout", serialized)
    }

    function suggestedFolderName(entries) {
        const catMap = [
            ["Game", "Games"],
            ["AudioVideo", "Media"],
            ["Audio", "Media"],
            ["Video", "Media"],
            ["Graphics", "Graphics"],
            ["Development", "Developer"],
            ["Network", "Internet"],
            ["Office", "Productivity"],
            ["Education", "Education"],
            ["Science", "Science"],
            ["Utility", "Utilities"],
            ["System", "Utilities"]
        ]
        for (const entry of entries) {
            const cats = entry?.categories ?? []
            for (const pair of catMap) {
                if (cats.includes(pair[0])) {
                    return pair[1]
                }
            }
        }
        return "Utilities"
    }

    function applyMoveItem(fromIdx, toIdx) {
        const list = arrangedItems.slice()
        if (fromIdx < 0 || fromIdx >= list.length || toIdx < 0 || toIdx > list.length) {
            return
        }
        const moved = list.splice(fromIdx, 1)[0]
        const adjusted = toIdx > fromIdx ? toIdx - 1 : toIdx
        list.splice(Math.max(0, Math.min(list.length, adjusted)), 0, moved)
        saveLayout(list)
    }

    function applyFolderDrop(draggedIdx, targetIdx) {
        const list = arrangedItems.slice()
        if (draggedIdx < 0 || draggedIdx >= list.length || targetIdx < 0 || targetIdx >= list.length || draggedIdx === targetIdx) {
            return
        }
        const dragged = list[draggedIdx]
        const target = list[targetIdx]
        if (dragged.type !== "app") {
            return
        }
        if (target.type === "app") {
            const newFolder = {
                type: "folder",
                id: "folder-" + Date.now() + "-" + Math.floor(Math.random() * 1000),
                name: suggestedFolderName([target.entry, dragged.entry]),
                entries: [target.entry, dragged.entry],
                appIds: [target.id, dragged.id]
            }
            list[targetIdx] = newFolder
            list.splice(draggedIdx, 1)
        } else if (target.type === "folder") {
            const updatedFolder = {
                type: "folder",
                id: target.id,
                name: target.name,
                entries: target.entries.concat([dragged.entry]),
                appIds: target.appIds.concat([dragged.id])
            }
            list[targetIdx] = updatedFolder
            list.splice(draggedIdx, 1)
        }
        saveLayout(list)
    }

    function renameFolder(folderId, newName) {
        const trimmed = newName.trim()
        if (trimmed === "") {
            return
        }
        const list = arrangedItems.map(item => {
            if (item.type === "folder" && item.id === folderId) {
                return {
                    type: "folder",
                    id: item.id,
                    name: trimmed,
                    entries: item.entries,
                    appIds: item.appIds
                }
            }
            return item
        })
        saveLayout(list)
    }

    function reorderInFolder(folderId, fromIdx, toIdx) {
        if (fromIdx === toIdx || fromIdx < 0 || toIdx < 0) {
            return
        }
        const list = arrangedItems.map(item => {
            if (item.type !== "folder" || item.id !== folderId) {
                return item
            }
            const ids = item.appIds.slice()
            const entries = item.entries.slice()
            if (fromIdx >= ids.length || toIdx >= ids.length) {
                return item
            }
            const movedId = ids.splice(fromIdx, 1)[0]
            const movedEntry = entries.splice(fromIdx, 1)[0]
            ids.splice(toIdx, 0, movedId)
            entries.splice(toIdx, 0, movedEntry)
            return {
                type: "folder",
                id: item.id,
                name: item.name,
                entries: entries,
                appIds: ids
            }
        })
        saveLayout(list)
    }

    function removeFromFolder(folderId, appId) {
        const list = arrangedItems.slice()
        const fIdx = list.findIndex(item => item.type === "folder" && item.id === folderId)
        if (fIdx < 0) {
            return
        }
        const folder = list[fIdx]
        const aIdx = folder.appIds.indexOf(appId)
        if (aIdx < 0) {
            return
        }
        const removedEntry = folder.entries[aIdx]
        const nextIds = folder.appIds.filter(id => id !== appId)
        const nextEntries = folder.entries.filter(e => e.id !== appId)
        if (nextIds.length >= 2) {
            list[fIdx] = {
                type: "folder",
                id: folder.id,
                name: folder.name,
                entries: nextEntries,
                appIds: nextIds
            }
            list.splice(fIdx + 1, 0, { type: "app", id: appId, entry: removedEntry })
        } else if (nextIds.length === 1) {
            list.splice(fIdx, 1,
                { type: "app", id: nextIds[0], entry: nextEntries[0] },
                { type: "app", id: appId, entry: removedEntry })
            openFolderId = ""
        } else {
            list.splice(fIdx, 1, { type: "app", id: appId, entry: removedEntry })
            openFolderId = ""
        }
        saveLayout(list)
    }

    // --- Grid geometry ---------------------------------------------------------

    readonly property int columns: looks.columns ?? 6
    readonly property int rows: looks.rows ?? 4
    readonly property int perPage: columns * rows
    readonly property real baseColumnPitch: looks.column_pitch ?? 160
    readonly property real baseRowPitch: looks.row_pitch ?? 120
    readonly property real searchBottom: (grid.showSearchBar || grid.isSearching)
        ? ((searchLooks.top ?? 24) + (searchLooks.height ?? 28) + 26)
        : 36
    readonly property real dotsReserve: (dotLooks.center_above_bottom ?? 40) + 28
    readonly property real gridScale: {
        if (width <= 0 || height <= 0) {
            return 1
        }
        const fitW = (width * 0.92) / (columns * baseColumnPitch)
        const fitH = Math.max(200, height - searchBottom - dotsReserve) / (rows * baseRowPitch)
        return Math.max(0.6, Math.min(1.55, Math.min(fitW, fitH)))
    }
    readonly property real scaledColumnPitch: Math.round(baseColumnPitch * gridScale)
    readonly property real scaledRowPitch: Math.round(baseRowPitch * gridScale)
    readonly property real scaledIconSize: Math.round((looks.icon_size ?? 64) * gridScale)
    readonly property real scaledGridTop: Math.round(
        searchBottom + Math.max(0, (height - searchBottom - dotsReserve - rows * scaledRowPitch) * 0.35))
    readonly property int pageCount: Math.max(1, Math.ceil(gridItems.length / perPage))
    onPageCountChanged: jumpToPage(Math.min(page, pageCount - 1))

    function cellXForColumn(column) {
        return Math.round(content.width / 2 + (column - grid.columns / 2) * scaledColumnPitch)
             + Math.round((grid.looks.columns_shift ?? 0) * grid.gridScale)
    }

    function cellYForRow(row) {
        return scaledGridTop + row * scaledRowPitch
    }

    function updateGridDropTarget(screenX, screenY) {
        if (draggedItemId === "" || isSearching) {
            dropAction = ""
            dropTargetIndex = -1
            return
        }
        const draggedIdx = gridItems.findIndex(it => it.id === draggedItemId)
        const dragged = draggedIdx >= 0 ? gridItems[draggedIdx] : null
        if (dragged === null) {
            dropAction = ""
            dropTargetIndex = -1
            return
        }
        const pageStart = page * perPage
        const pageEnd = Math.min(gridItems.length, pageStart + perPage)
        const firstCellX = cellXForColumn(0)
        const colFloat = (screenX - firstCellX) / scaledColumnPitch
        const rowFloat = (screenY - scaledGridTop) / scaledRowPitch
        const col = Math.max(0, Math.min(columns - 1, Math.floor(colFloat)))
        const row = Math.max(0, Math.min(rows - 1, Math.floor(rowFloat)))
        const slotOnPage = row * columns + col
        const candidateIdx = Math.min(pageEnd, pageStart + slotOnPage)

        // Check if pointer is close to an existing icon center on this page (for folder creation/add).
        if (dragged.type === "app" && candidateIdx < pageEnd && candidateIdx !== draggedIdx) {
            const centerX = cellXForColumn(col) + scaledColumnPitch / 2
            const centerY = cellYForRow(row) + scaledIconSize / 2
            if (Math.hypot(screenX - centerX, screenY - centerY) <= scaledIconSize * 0.44) {
                dropAction = "folder"
                dropTargetIndex = candidateIdx
                return
            }
        }

        // Otherwise, determine insertion slot (before or after the hovered cell).
        const cellCenterX = cellXForColumn(col) + scaledColumnPitch / 2
        let insertIdx = pageStart + slotOnPage + (screenX > cellCenterX ? 1 : 0)
        insertIdx = Math.max(pageStart, Math.min(pageEnd, insertIdx))
        dropAction = "move"
        dropTargetIndex = insertIdx
    }

    Timer {
        id: edgeTurnTimer
        interval: 480
        property int direction: 0
        onTriggered: {
            if (grid.draggedItem === null || grid.draggingToDock || direction === 0) {
                return
            }
            const next = grid.page + direction
            if (next >= 0 && next < grid.pageCount) {
                grid.slideToPage(next)
            }
        }
    }

    // --- Which page is shown --------------------------------------------------

    property real stripPosition: 0
    readonly property int page: Math.max(0, Math.min(pageCount - 1, Math.round(stripPosition)))

    NumberAnimation {
        id: slide
        target: grid
        property: "stripPosition"
        duration: grid.pageMotion.duration_ms ?? 250
        easing.type: ThemeValues.easing(grid.pageMotion.curve)
    }

    function jumpToPage(number) {
        slide.stop()
        stripPosition = number
    }

    function slideToPage(number) {
        const target = Math.max(0, Math.min(pageCount - 1, number))
        if (pageMotion.kind === "none") {
            jumpToPage(target)
            return
        }
        slide.stop()
        slide.from = stripPosition
        slide.to = target
        slide.start()
    }

    function turnPage(by) {
        slideToPage((slide.running ? slide.to : page) + by)
    }

    // --- Pulling the strip by hand ---------------------------------------------

    property bool pulling: false
    property int pullHomePage: 0
    property real pullStartPosition: 0
    property bool pullMomentumBlocked: false
    property bool wheelCooldownActive: false
    readonly property real pullShareThatTurns: 0.08
    readonly property real pullSensitivity: 1.6

    function pullBy(pixels) {
        if (!pulling) {
            pullHomePage = slide.running ? slide.to : page
            slide.stop()
            pulling = true
            pullStartPosition = stripPosition
        }
        const wanted = stripPosition - (pixels * pullSensitivity) / Math.max(1, content.width)
        const least = Math.max(0, pullHomePage - 1)
        const most = Math.min(pageCount - 1, pullHomePage + 1)
        stripPosition = Math.max(least, Math.min(most, wanted))
    }

    function endPull() {
        if (!pulling) {
            return
        }
        pulling = false
        const pulled = stripPosition - pullStartPosition
        if (Math.abs(pulled) < pullShareThatTurns) {
            slideToPage(pullHomePage)
            return
        }
        slideToPage(pulled > 0 ? Math.min(pageCount - 1, pullHomePage + 1) : Math.max(0, pullHomePage - 1))
    }

    Timer {
        id: pullQuiet
        interval: 180
        onTriggered: {
            grid.pullMomentumBlocked = false
            grid.endPull()
        }
    }

    Timer {
        id: wheelCooldown
        interval: 280
        onTriggered: grid.wheelCooldownActive = false
    }

    function scrolled(wheel) {
        if (openFolder !== null) {
            return
        }
        const notchUnits = 120
        const angle = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y)
            ? wheel.angleDelta.x : wheel.angleDelta.y
        const hasDistance = wheel.pixelDelta.x !== 0 || wheel.pixelDelta.y !== 0
        const distance = Math.abs(wheel.pixelDelta.x) > Math.abs(wheel.pixelDelta.y)
            ? wheel.pixelDelta.x : wheel.pixelDelta.y

        if (wheel.phase === Qt.ScrollBegin) {
            pullMomentumBlocked = false
            pullQuiet.stop()
        }

        // Ignore trailing trackpad momentum after a swipe ends so one flick
        // turns one page instead of cascading across several pages.
        if (wheel.phase === Qt.ScrollMomentum && pullMomentumBlocked) {
            pullQuiet.restart()
            return
        }

        if (wheel.phase === Qt.ScrollEnd) {
            pullQuiet.stop()
            if (pulling) {
                endPull()
            }
            pullMomentumBlocked = true
            pullQuiet.restart()
            return
        }

        // Discrete mouse wheel notches or Wayland devices reporting NoScrollPhase
        // with large angle deltas: turn at most one page per cooldown window.
        const fromWheel = !hasDistance || (wheel.phase === Qt.NoScrollPhase && Math.abs(angle) >= notchUnits)
        if (fromWheel) {
            if (angle !== 0 && !wheelCooldownActive && !slide.running) {
                wheelCooldownActive = true
                wheelCooldown.restart()
                turnPage(angle < 0 ? 1 : -1)
            }
            return
        }

        pullBy(distance)
        pullQuiet.restart()
    }

    // Reusable folder miniature icon component (3x3 mini-grid).
    component FolderMiniature: Item {
        id: mini
        required property var entries
        required property real size
        property bool highlighted: false

        width: size
        height: size

        readonly property real cornerRadius: Math.round(size * (grid.isSeaLion ? 0.20 : 0.22))

        Fill {
            visible: grid.folderLooks.icon_background !== undefined
            anchors.fill: parent
            fill: grid.folderLooks.icon_background ?? ({ color: "#00000000" })
            themeDirectory: grid.themeDirectory
        }
        Rectangle {
            visible: grid.folderLooks.icon_background === undefined
            anchors.fill: parent
            radius: mini.cornerRadius
            gradient: grid.isSeaLion ? seaLionGrad : null
            color: grid.isSeaLion ? "transparent" : ThemeValues.color("#c8c8cc62")
            border.width: grid.isSeaLion ? 1 : (mini.highlighted ? 1 : 0)
            border.color: mini.highlighted
                ? ThemeValues.color("#ffffffcc")
                : ThemeValues.color(grid.isSeaLion ? "#00000090" : "#ffffff24")

            Gradient {
                id: seaLionGrad
                GradientStop { position: 0.0; color: ThemeValues.color("#1c1e24cc") }
                GradientStop { position: 1.0; color: ThemeValues.color("#2d3038cc") }
            }
        }
        Rectangle {
            visible: mini.highlighted
            anchors.fill: parent
            anchors.margins: -4
            radius: mini.cornerRadius + 4
            color: "transparent"
            border.width: 2
            border.color: ThemeValues.color("#ffffffcc")
        }

        Grid {
            readonly property real pad: Math.round(mini.size * 0.14)
            readonly property real gap: Math.max(2, Math.round(mini.size * 0.05))
            readonly property real cellSz: Math.floor((mini.size - 2 * pad - 2 * gap) / 3)
            anchors.centerIn: parent
            columns: 3
            spacing: gap

            Repeater {
                model: mini.entries.slice(0, 9)

                Image {
                    required property var modelData
                    width: parent.cellSz
                    height: parent.cellSz
                    sourceSize: Qt.size(Math.max(16, width * 2), Math.max(16, height * 2))
                    asynchronous: !source.toString().startsWith("image://icon/")
                    source: grid.iconFor(modelData)
                    smooth: true
                    mipmap: true
                }
            }
        }
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: grid.open && (grid.contentReady || !grid.holdingBack) ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: grid.open ? grid.openDuration : grid.closeDuration }
        }

        // Watches pointer position and release above all cells/overlays so a
        // dragged icon can never get stuck if a cell MouseArea loses grab.
        Item {
            anchors.fill: parent
            z: 100

            PointHandler {
                id: dragWatcher
                acceptedButtons: Qt.LeftButton
                onPointChanged: {
                    if (!active) {
                        return
                    }
                    const px = point.position.x
                    const py = point.position.y
                    if (grid.draggedItem !== null) {
                        grid.dragPointerX = px
                        grid.dragPointerY = py
                        if (grid.draggedItem.type !== "folder" && py >= content.height - 96) {
                            edgeTurnTimer.stop()
                            grid.draggingToDock = true
                            grid.dropAction = ""
                            grid.dropTargetIndex = -1
                            grid.dragMoved(grid.draggedItem.entry, grid.iconFor(grid.draggedItem.entry), px, py)
                            return
                        }
                        if (grid.draggingToDock) {
                            grid.draggingToDock = false
                            grid.dragGivenUp()
                        }
                        if (!grid.isSearching) {
                            if (px < 60 && grid.page > 0) {
                                if (!edgeTurnTimer.running || edgeTurnTimer.direction !== -1) {
                                    edgeTurnTimer.direction = -1
                                    edgeTurnTimer.restart()
                                }
                            } else if (px > content.width - 60 && grid.page < grid.pageCount - 1) {
                                if (!edgeTurnTimer.running || edgeTurnTimer.direction !== 1) {
                                    edgeTurnTimer.direction = 1
                                    edgeTurnTimer.restart()
                                }
                            } else {
                                edgeTurnTimer.stop()
                            }
                            grid.updateGridDropTarget(px, py)
                        }
                    } else if (grid.folderDraggedEntry !== null) {
                        grid.folderDragX = px
                        grid.folderDragY = py
                        const ptPanel = content.mapToItem(folderPanel, px, py)
                        const outside = ptPanel.x < -12 || ptPanel.x > folderPanel.width + 12
                            || ptPanel.y < -12 || ptPanel.y > folderPanel.height + 12
                        grid.folderDragOutside = outside
                        if (outside) {
                            grid.folderDropIndex = -1
                        } else {
                            const ptGrid = content.mapToItem(folderGrid, px, py)
                            const activeCols = folderOverlay.maxCols
                            const col = Math.max(0, Math.min(activeCols - 1, Math.floor(ptGrid.x / folderOverlay.cellW)))
                            const row = Math.max(0, Math.min(folderOverlay.folderRows - 1, Math.floor(ptGrid.y / folderOverlay.cellH)))
                            const maxIdx = Math.max(0, (grid.openFolder?.entries.length ?? 1) - 1)
                            grid.folderDropIndex = Math.max(0, Math.min(maxIdx, row * activeCols + col))
                        }
                    }
                }
                onActiveChanged: {
                    if (!active) {
                        grid.finishGridDrag()
                        grid.finishFolderDrag()
                    }
                }
            }
        }

        Item {
            id: backdropClip
            readonly property bool hasBlur: (grid.looks.background_blur ?? 0) > 0
            readonly property int blurPad: hasBlur ? 96 : 0
            anchors.fill: parent
            clip: true

            Loader {
                id: backdrop
                anchors.fill: parent
                anchors.margins: -backdropClip.blurPad
                active: grid.awake
                sourceComponent: Fill {
                    fill: grid.desktopFill
                    themeDirectory: grid.themeDirectory
                    layer.enabled: backdropClip.hasBlur
                    layer.effect: MultiEffect {
                        readonly property real baseOffset: grid.theme.blur?.offset ?? 1.7
                        readonly property real chosenOffset: grid.choices?.value("blur", "offset") ?? baseOffset
                        readonly property real blurScale: baseOffset > 0 ? chosenOffset / baseOffset : 1.0
                        blurEnabled: backdropClip.hasBlur
                        blurMax: 64
                        blur: Math.min(1, (3 * (grid.looks.background_blur ?? 0) * blurScale) / 64)
                        autoPaddingEnabled: false
                    }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            color: ThemeValues.color(grid.looks.background_veil ?? "#00000000")
        }

        // A press on empty space closes; a drag pulls the pages; the wheel
        // and the touchpad turn them.
        MouseArea {
            anchors.fill: parent

            property real lastX: 0
            property real pressedX: 0
            property bool dragging: false
            readonly property real dragStartDistance: 8

            onPressed: mouse => {
                pressedX = mouse.x
                lastX = mouse.x
                dragging = false
            }
            onPositionChanged: mouse => {
                if (!pressed || grid.openFolder !== null) {
                    return
                }
                if (!dragging && Math.abs(mouse.x - pressedX) < dragStartDistance) {
                    return
                }
                dragging = true
                grid.pullBy(mouse.x - lastX)
                lastX = mouse.x
            }
            onReleased: {
                if (dragging) {
                    grid.endPull()
                } else if (grid.openFolder !== null) {
                    grid.openFolderId = ""
                } else {
                    grid.close()
                }
            }
            onCanceled: grid.endPull()
            onWheel: wheel => grid.scrolled(wheel)
        }

        Item {
            id: foreground
            anchors.fill: parent
            scale: grid.open || grid.motion.kind !== "zoom" ? 1 : grid.awayScale
            Behavior on scale {
                NumberAnimation {
                    duration: grid.open ? grid.openDuration : grid.closeDuration
                    easing.type: grid.open ? Easing.OutQuad : Easing.InQuad
                }
            }

            // --- The icons ----------------------------------------------------

            Item {
                id: strip
                x: -Math.round(grid.stripPosition * content.width)
                width: content.width
                height: content.height
                opacity: grid.openFolder !== null && !grid.isSeaLion ? 0.0 : 1.0
                scale: grid.openFolder !== null && !grid.isSeaLion ? 0.92 : 1.0
                Behavior on opacity {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                Repeater {
                    model: grid.pageCount

                    Loader {
                        id: page

                        required property int index
                        readonly property real distance: Math.abs(index - grid.stripPosition)

                        x: index * content.width
                        width: content.width
                        height: content.height
                        active: grid.awake && (distance < 2 || index === grid.draggedPage)
                        asynchronous: distance >= 0.5
                        visible: distance < 1

                        sourceComponent: Item {
                            Repeater {
                                model: grid.gridItems.slice(page.index * grid.perPage,
                                                            (page.index + 1) * grid.perPage)

                                Item {
                                    id: cell

                                    required property var modelData
                                    required property int index

                                    readonly property int globalIndex: page.index * grid.perPage + index
                                    readonly property int column: index % grid.columns
                                    readonly property int row: Math.floor(index / grid.columns)
                                    readonly property real iconSize: grid.scaledIconSize
                                    readonly property real labelBaseline: Math.round(
                                        (grid.looks.label_baseline ?? ((grid.looks.icon_size ?? 64) + 18)) * grid.gridScale)
                                    readonly property bool isFolder: modelData.type === "folder"
                                    readonly property bool isFolderTarget:
                                        grid.dropAction === "folder" && grid.dropTargetIndex === globalIndex

                                    readonly property bool isThisOpenFolder:
                                        grid.openFolder !== null && cell.modelData.id === grid.openFolder.id

                                    width: grid.scaledColumnPitch
                                    height: grid.scaledRowPitch
                                    x: grid.cellXForColumn(column)
                                    y: {
                                        const base = grid.cellYForRow(row)
                                        if (!grid.isSeaLion || grid.openFolder === null) {
                                            return base
                                        }
                                        return row <= grid.lastFolderRow
                                            ? base - folderOverlay.seaLionUpShift
                                            : base - folderOverlay.seaLionUpShift + folderOverlay.drawerHeight
                                    }
                                    opacity: grid.isSeaLion && grid.openFolder !== null && !isThisOpenFolder ? 0.22 : 1.0
                                    Behavior on y {
                                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on opacity {
                                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                                    }

                                    // Drop-to-create-folder highlight ring around app targets.
                                    Rectangle {
                                        visible: cell.isFolderTarget && !cell.isFolder
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: -6
                                        width: cell.iconSize + 12
                                        height: cell.iconSize + 12
                                        radius: Math.round(width * 0.22)
                                        color: ThemeValues.color("#ffffff24")
                                        border.width: 2
                                        border.color: ThemeValues.color("#ffffffcc")
                                    }

                                    Image {
                                        id: icon
                                        visible: !cell.isFolder
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: cell.iconSize
                                        height: cell.iconSize
                                        sourceSize: Qt.size(width, height)
                                        asynchronous: !source.toString().startsWith("image://icon/")
                                        source: !cell.isFolder ? grid.iconFor(cell.modelData.entry) : ""
                                        opacity: press.dragging ? 0.25 : (press.pressed ? 0.6 : 1)

                                        readonly property bool waiting: !cell.isFolder && page.distance < 0.5 && status === Image.Loading
                                        onWaitingChanged: grid.iconsWaiting += waiting ? 1 : -1
                                        Component.onCompleted: {
                                            if (waiting) {
                                                grid.iconsWaiting += 1
                                            }
                                        }
                                        Component.onDestruction: {
                                            if (waiting) {
                                                grid.iconsWaiting -= 1
                                            }
                                        }
                                        layer.enabled: grid.isSeaLion
                                        layer.effect: MultiEffect {
                                            blurMax: 24
                                            shadowEnabled: true
                                            shadowColor: "#75000000"
                                            shadowBlur: 0.42
                                            shadowVerticalOffset: Math.round(4 * Math.max(0.8, grid.gridScale))
                                            shadowHorizontalOffset: 0
                                        }
                                    }

                                    FolderMiniature {
                                        visible: cell.isFolder
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        entries: cell.isFolder ? cell.modelData.entries : []
                                        size: cell.iconSize
                                        highlighted: cell.isFolderTarget
                                        opacity: press.dragging ? 0.25 : (press.pressed ? 0.6 : 1)
                                        layer.enabled: grid.isSeaLion
                                        layer.effect: MultiEffect {
                                            blurMax: 24
                                            shadowEnabled: true
                                            shadowColor: "#75000000"
                                            shadowBlur: 0.42
                                            shadowVerticalOffset: Math.round(4 * Math.max(0.8, grid.gridScale))
                                            shadowHorizontalOffset: 0
                                        }
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width - 8
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        y: cell.labelBaseline - baselineOffset
                                        text: cell.isFolder
                                            ? cell.modelData.name
                                            : ApplicationName.of(cell.modelData.entry, grid.choices)
                                        opacity: (cell.isThisOpenFolder && grid.isSeaLion && grid.openFolder !== null) ? 0.0 : 1.0
                                        Behavior on opacity { NumberAnimation { duration: 160 } }
                                        color: ThemeValues.color(grid.looks.label_color ?? "#ffffff")
                                        font.family: grid.theme.fonts.app_grid_label.family
                                        font.pixelSize: Math.round(
                                            grid.theme.fonts.app_grid_label.size
                                            * Math.max(0.85, Math.min(1.25, grid.gridScale)))
                                        font.bold: grid.theme.fonts.app_grid_label.bold ?? false
                                        style: grid.looks.label_shadow_color !== undefined ? Text.Raised : Text.Normal
                                        styleColor: ThemeValues.color(grid.looks.label_shadow_color ?? "#00000000")
                                    }

                                    MouseArea {
                                        id: press
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        preventStealing: true
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: cell.iconSize + 24
                                        height: cell.labelBaseline + 6

                                        readonly property real dragStartDistance: 8
                                        property real pressedX: 0
                                        property real pressedY: 0
                                        readonly property bool dragging: grid.draggedItemId === cell.modelData.id
                                        property bool wasDragged: false

                                        onPressed: mouse => {
                                            if (grid.openFolder !== null) {
                                                return
                                            }
                                            pressedX = mouse.x
                                            pressedY = mouse.y
                                            wasDragged = false
                                            if (mouse.button === Qt.RightButton && !cell.isFolder) {
                                                const point = mapToItem(null, mouse.x, mouse.y)
                                                grid.openMenu(cell.modelData.entry, point.x, point.y)
                                            }
                                        }
                                        onPositionChanged: mouse => {
                                            if (!pressed || grid.openFolder !== null) {
                                                return
                                            }
                                            if (!dragging
                                                && Math.hypot(mouse.x - pressedX, mouse.y - pressedY) < dragStartDistance) {
                                                return
                                            }
                                            const point = mapToItem(content, mouse.x, mouse.y)
                                            grid.dragPointerX = point.x
                                            grid.dragPointerY = point.y
                                            grid.draggedItemId = cell.modelData.id
                                            wasDragged = true

                                            // Dragging an app down to the Dock keeps the existing Dock handoff.
                                            if (!cell.isFolder && point.y >= content.height - 96) {
                                                edgeTurnTimer.stop()
                                                grid.draggingToDock = true
                                                grid.dropAction = ""
                                                grid.dropTargetIndex = -1
                                                grid.dragMoved(cell.modelData.entry, icon.source, point.x, point.y)
                                                return
                                            }

                                            if (grid.draggingToDock) {
                                                grid.draggingToDock = false
                                                grid.dragGivenUp()
                                            }

                                            if (!grid.isSearching) {
                                                if (point.x < 60 && grid.page > 0) {
                                                    if (!edgeTurnTimer.running || edgeTurnTimer.direction !== -1) {
                                                        edgeTurnTimer.direction = -1
                                                        edgeTurnTimer.restart()
                                                    }
                                                } else if (point.x > content.width - 60 && grid.page < grid.pageCount - 1) {
                                                    if (!edgeTurnTimer.running || edgeTurnTimer.direction !== 1) {
                                                        edgeTurnTimer.direction = 1
                                                        edgeTurnTimer.restart()
                                                    }
                                                } else {
                                                    edgeTurnTimer.stop()
                                                }
                                                grid.updateGridDropTarget(point.x, point.y)
                                            }
                                        }
                                        onReleased: grid.finishGridDrag()
                                        onPressedChanged: {
                                            if (!pressed && dragging) {
                                                grid.finishGridDrag()
                                            }
                                        }
                                        onCanceled: {
                                            if (dragging) {
                                                grid.finishGridDrag()
                                            }
                                        }
                                        onClicked: mouse => {
                                            if (wasDragged || mouse.button === Qt.RightButton || grid.openFolder !== null) {
                                                return
                                            }
                                            if (cell.isFolder) {
                                                grid.lastFolderRow = cell.row
                                                grid.lastFolderIconX = grid.cellXForColumn(cell.column) + grid.scaledColumnPitch / 2
                                                grid.lastFolderIconY = grid.cellYForRow(cell.row) + grid.scaledIconSize / 2
                                                grid.openFolderId = cell.modelData.id
                                            } else {
                                                StartProgram.start(Quickshell, cell.modelData.entry, null)
                                                grid.close()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Floating drag ghost inside the grid (when not handing off to Dock).
            Item {
                visible: grid.draggedItem !== null && !grid.draggingToDock
                x: grid.dragPointerX - width / 2
                y: grid.dragPointerY - height / 2
                width: grid.scaledIconSize
                height: grid.scaledIconSize
                scale: 1.08
                opacity: 0.92
                z: 20

                Image {
                    visible: grid.draggedItem !== null && grid.draggedItem.type === "app"
                    anchors.fill: parent
                    sourceSize: Qt.size(width, height)
                    source: grid.draggedItem !== null && grid.draggedItem.type === "app"
                        ? grid.iconFor(grid.draggedItem.entry) : ""
                }
                FolderMiniature {
                    visible: grid.draggedItem !== null && grid.draggedItem.type === "folder"
                    anchors.fill: parent
                    entries: grid.draggedItem !== null && grid.draggedItem.type === "folder"
                        ? grid.draggedItem.entries : []
                    size: parent.width
                }
            }

            // --- Open Folder Overlay -------------------------------------------

            Item {
                id: folderOverlay
                readonly property bool active: grid.openFolder !== null
                property real anim: active ? 1.0 : 0.0
                Behavior on anim {
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                visible: active || anim > 0.01
                anchors.fill: parent
                z: 10

                // Capture clicks outside the folder panel to close the folder.
                MouseArea {
                    anchors.fill: parent
                    onClicked: grid.openFolderId = ""
                }

                readonly property int maxCols: grid.isSeaLion ? Math.min(7, grid.columns) : 7
                readonly property int folderCols: grid.isSeaLion
                    ? Math.min(maxCols, Math.max(1, grid.openFolder?.entries.length ?? 1))
                    : Math.min(maxCols, Math.max(4, grid.openFolder?.entries.length ?? 4))
                readonly property int folderRows: Math.max(1, Math.ceil((grid.openFolder?.entries.length ?? 0) / maxCols))
                readonly property real cellW: grid.isSeaLion
                    ? grid.scaledColumnPitch
                    : Math.floor((folderPanel.targetW - 80) / 7)
                readonly property real cellH: grid.isSeaLion
                    ? grid.scaledRowPitch
                    : Math.round(118 * grid.gridScale)
                readonly property real titleH: grid.isSeaLion ? Math.round(44 * grid.gridScale) : 0
                readonly property real drawerHeight: Math.min(
                    content.height - 150,
                    titleH + folderRows * cellH + 28)
                readonly property real naturalDrawerY: grid.cellYForRow(grid.lastFolderRow) + grid.scaledRowPitch - 6
                readonly property real seaLionDrawerY: Math.max(
                    grid.scaledGridTop + grid.scaledRowPitch * 0.55,
                    Math.min(naturalDrawerY, content.height - 115 - drawerHeight))
                readonly property real seaLionUpShift: Math.max(0, naturalDrawerY - seaLionDrawerY)

                // Mojave: editable folder title sits centered ABOVE the frosted box.
                TextInput {
                    id: mojaveTitleInput
                    visible: !grid.isSeaLion
                    anchors {
                        bottom: folderPanel.top
                        bottomMargin: Math.round(18 * grid.gridScale)
                        horizontalCenter: folderPanel.horizontalCenter
                    }
                    width: Math.min(content.width - 120, folderPanel.width)
                    horizontalAlignment: TextInput.AlignHCenter
                    text: grid.openFolder?.name ?? ""
                    color: "#ffffff"
                    font.family: grid.theme.fonts.interface.family
                    font.pixelSize: Math.round(28 * Math.max(0.85, Math.min(1.2, grid.gridScale)))
                    font.weight: Font.Light
                    opacity: folderOverlay.anim
                    selectByMouse: true
                    onAccepted: {
                        if (grid.openFolder !== null) {
                            grid.renameFolder(grid.openFolder.id, text)
                        }
                        searchField.forceActiveFocus()
                    }
                    onEditingFinished: {
                        if (grid.openFolder !== null) {
                            grid.renameFolder(grid.openFolder.id, text)
                        }
                    }
                }

                Item {
                    id: folderPanel
                    readonly property real targetW: grid.isSeaLion
                        ? content.width
                        : Math.max(content.width * 0.86, Math.min(content.width - 80, Math.round(1120 * grid.gridScale)))
                    readonly property real targetH: grid.isSeaLion
                        ? folderOverlay.drawerHeight
                        : Math.min(content.height - 160, folderOverlay.folderRows * folderOverlay.cellH + 44)
                    readonly property real targetX: grid.isSeaLion ? 0 : Math.round((content.width - targetW) / 2)
                    readonly property real targetY: grid.isSeaLion
                        ? folderOverlay.seaLionDrawerY
                        : Math.round((content.height - targetH) / 2) + 12

                    readonly property real startScale: Math.max(0.12, grid.scaledIconSize / Math.max(1, targetH))
                    width: targetW
                    height: grid.isSeaLion ? Math.round(targetH * folderOverlay.anim) : targetH
                    x: grid.isSeaLion
                        ? 0
                        : targetX + (1 - folderOverlay.anim) * (grid.lastFolderIconX - (targetX + targetW / 2))
                    y: grid.isSeaLion
                        ? targetY
                        : targetY + (1 - folderOverlay.anim) * (grid.lastFolderIconY - (targetY + targetH / 2))
                    scale: grid.isSeaLion ? 1.0 : (startScale + (1.0 - startScale) * folderOverlay.anim)
                    opacity: grid.isSeaLion ? 1.0 : Math.min(1.0, folderOverlay.anim * 1.4)
                    clip: grid.isSeaLion

                    // Consume clicks on the panel itself so they don't close the folder.
                    MouseArea {
                        anchors.fill: parent
                        onPressed: mouse => mouse.accepted = true
                    }

                    // Mavericks / Sea-Lion Launchpad drawer (with optional Mountain Lion tiled linen)
                    Item {
                        visible: grid.isSeaLion
                        anchors.fill: parent

                        readonly property string agBase: "file://" + grid.themeDirectory + "/images/app_grid/"
                        readonly property real arrowX: Math.max(24, Math.min(parent.width - 83, Math.round(grid.lastFolderIconX - 29.5)))
                        readonly property bool useLinen: grid.linenFolders && folderLinenImg.status === Image.Ready

                        // Mountain Lion tiled linen drawer with subtle recessed inner shadows & notch
                        Item {
                            visible: parent.useLinen
                            x: 0
                            y: 22
                            width: parent.width
                            height: Math.max(0, parent.height - 44)
                            clip: true

                            Image {
                                id: folderLinenImg
                                anchors.fill: parent
                                source: grid.linenFolders ? grid.linenFolderTile : ""
                                fillMode: Image.Tile
                                asynchronous: false
                            }
                            // Subtle dark glaze to match Mountain Lion's recessed folder linen tone
                            Rectangle {
                                anchors.fill: parent
                                color: "#28000000"
                            }
                            // Recessed top inner shadow & bottom inner shadow
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 18
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "#80000000" }
                                    GradientStop { position: 1.0; color: "#00000000" }
                                }
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 16
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "#00000000" }
                                    GradientStop { position: 1.0; color: "#68000000" }
                                }
                            }
                            // Crisp 1px top/bottom bevel seams
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 1
                                color: "#4dffffff"
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 1
                                color: "#38ffffff"
                            }
                        }

                        // Upward linen notch pointing at the opened folder icon
                        Canvas {
                            visible: parent.useLinen
                            x: parent.arrowX + 14
                            y: 8
                            width: 30
                            height: 15
                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                ctx.beginPath()
                                ctx.moveTo(0, 15)
                                ctx.lineTo(15, 1)
                                ctx.lineTo(30, 15)
                                ctx.closePath()
                                ctx.fillStyle = "#4d5662"
                                ctx.fill()
                                ctx.strokeStyle = "rgba(255,255,255,0.28)"
                                ctx.lineWidth = 1
                                ctx.beginPath()
                                ctx.moveTo(0.5, 14.5)
                                ctx.lineTo(15, 1)
                                ctx.lineTo(29.5, 14.5)
                                ctx.stroke()
                            }
                        }

                        Rectangle {
                            visible: !parent.useLinen && folderGradientImg.status === Image.Ready
                            x: 0
                            y: 22
                            width: parent.width
                            height: Math.max(0, parent.height - 44)
                            color: ThemeValues.color("#00000048")
                        }
                        Image {
                            id: folderGradientImg
                            visible: !parent.useLinen
                            x: 0
                            y: 22
                            width: parent.width
                            height: Math.max(0, parent.height - 44)
                            source: parent.agBase + "folder-gradient.png"
                            asynchronous: false
                        }
                        Image {
                            visible: !parent.useLinen && folderGradientImg.status === Image.Ready
                            x: 0; y: 0; width: parent.arrowX; height: 58
                            source: parent.agBase + "folder-border-top.png"
                            asynchronous: false
                        }
                        Image {
                            visible: !parent.useLinen && folderGradientImg.status === Image.Ready
                            x: parent.arrowX; y: 0; width: 59; height: 58
                            source: parent.agBase + "folder-arrow-top.png"
                            asynchronous: false
                        }
                        Image {
                            visible: !parent.useLinen && folderGradientImg.status === Image.Ready
                            x: parent.arrowX + 59; y: 0; width: Math.max(0, parent.width - (parent.arrowX + 59)); height: 58
                            source: parent.agBase + "folder-border-top.png"
                            asynchronous: false
                        }
                        Image {
                            visible: !parent.useLinen && folderGradientImg.status === Image.Ready
                            anchors.bottom: parent.bottom
                            width: parent.width; height: 52
                            source: parent.agBase + "folder-border-bottom.png"
                            asynchronous: false
                        }
                        Rectangle {
                            visible: !parent.useLinen && folderGradientImg.status !== Image.Ready
                            anchors.fill: parent
                            color: ThemeValues.color("#181b20e6")
                            border.width: 1
                            border.color: ThemeValues.color("#000000c0")
                        }
                    }
                    Rectangle {
                        visible: !grid.isSeaLion
                        anchors.fill: parent
                        radius: 28
                        color: ThemeValues.color(grid.isDark ? "#1e1e2478" : "#ffffff48")
                        border.width: 1
                        border.color: ThemeValues.color("#ffffff38")
                    }

                    // Mavericks: editable folder title inside the top-left of the drawer.
                    TextInput {
                        id: folderTitleInput
                        visible: grid.isSeaLion
                        x: grid.cellXForColumn(0) + 18
                        y: 34
                        width: parent.width - x - 40
                        horizontalAlignment: TextInput.AlignLeft
                        text: grid.openFolder?.name ?? ""
                        color: ThemeValues.color(grid.folderLooks.title_color ?? grid.looks.label_color ?? "#ffffff")
                        font.family: grid.theme.fonts.interface.family
                        font.pixelSize: Math.round(18 * Math.max(0.85, Math.min(1.2, grid.gridScale)))
                        font.bold: false
                        selectByMouse: true
                        onAccepted: {
                            if (grid.openFolder !== null) {
                                grid.renameFolder(grid.openFolder.id, text)
                            }
                            searchField.forceActiveFocus()
                        }
                        onEditingFinished: {
                            if (grid.openFolder !== null) {
                                grid.renameFolder(grid.openFolder.id, text)
                            }
                        }
                    }

                    Flickable {
                        id: folderFlick
                        x: grid.isSeaLion ? grid.cellXForColumn(0) : 40
                        y: grid.isSeaLion ? folderOverlay.titleH + 22 : 22
                        width: grid.isSeaLion
                            ? folderOverlay.maxCols * folderOverlay.cellW
                            : Math.max(0, parent.width - 80)
                        height: grid.isSeaLion
                            ? Math.max(0, parent.height - y - 6)
                            : Math.max(0, parent.height - 44)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height
                        contentWidth: width
                        contentHeight: folderGrid.height
                        onVisibleChanged: {
                            if (!visible) {
                                contentY = 0
                            }
                        }

                        Connections {
                            target: grid
                            function onOpenFolderIdChanged() {
                                folderFlick.contentY = 0
                            }
                        }

                        Grid {
                            id: folderGrid
                            x: Math.max(0, Math.round((folderFlick.width - width) / 2))
                            y: height < folderFlick.height
                                ? Math.round((folderFlick.height - height) / 2)
                                : 0
                            columns: folderOverlay.maxCols
                            columnSpacing: 0
                            rowSpacing: 0

                        Repeater {
                            model: grid.openFolder?.entries ?? []

                            Item {
                                id: fCell
                                required property var modelData
                                required property int index

                                width: folderOverlay.cellW
                                height: folderOverlay.cellH

                                readonly property real iconSz: Math.round(grid.scaledIconSize * 0.92)
                                readonly property real labelBase: Math.round((grid.looks.label_baseline ?? 82) * grid.gridScale * 0.92)
                                readonly property int miniCol: index % 3
                                readonly property int miniRow: Math.floor(index / 3)
                                readonly property int gridCol: index % folderOverlay.maxCols
                                readonly property int gridRow: Math.floor(index / folderOverlay.maxCols)
                                readonly property real miniX: folderPanel.targetW * (0.24 + miniCol * 0.26) - folderFlick.x - folderGrid.x
                                readonly property real miniY: folderPanel.targetH * (0.24 + miniRow * 0.26) - folderFlick.y - folderGrid.y
                                readonly property real gridX: gridCol * folderOverlay.cellW + folderOverlay.cellW / 2
                                readonly property real gridY: gridRow * folderOverlay.cellH + iconSz / 2
                                readonly property real slideX: (!grid.isSeaLion && index < 9)
                                    ? (1.0 - folderOverlay.anim) * (miniX - gridX) : 0
                                readonly property real slideY: (!grid.isSeaLion && index < 9)
                                    ? (1.0 - folderOverlay.anim) * (miniY - gridY) : 0
                                opacity: (!grid.isSeaLion && index >= 9)
                                    ? Math.max(0, (folderOverlay.anim - 0.3) / 0.7) : 1.0

                                Image {
                                    id: fIcon
                                    x: Math.round((parent.width - width) / 2 + fCell.slideX)
                                    y: Math.round(fCell.slideY)
                                    width: fCell.iconSz
                                    height: fCell.iconSz
                                    sourceSize: Qt.size(width, height)
                                    asynchronous: !source.toString().startsWith("image://icon/")
                                    source: grid.iconFor(fCell.modelData)
                                    opacity: fPress.dragging ? 0.25 : (fPress.pressed ? 0.6 : 1)
                                    layer.enabled: grid.isSeaLion
                                    layer.effect: MultiEffect {
                                        blurMax: 24
                                        shadowEnabled: true
                                        shadowColor: "#75000000"
                                        shadowBlur: 0.42
                                        shadowVerticalOffset: Math.round(4 * Math.max(0.8, grid.gridScale))
                                        shadowHorizontalOffset: 0
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width - 8
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    y: fCell.labelBase - baselineOffset
                                    opacity: !grid.isSeaLion ? Math.max(0, (folderOverlay.anim - 0.35) / 0.65) : 1.0
                                    text: ApplicationName.of(fCell.modelData, grid.choices)
                                    color: ThemeValues.color(grid.looks.label_color ?? "#ffffff")
                                    font.family: grid.theme.fonts.app_grid_label.family
                                    font.pixelSize: Math.round(
                                        grid.theme.fonts.app_grid_label.size
                                        * Math.max(0.85, Math.min(1.2, grid.gridScale)))
                                    font.bold: grid.theme.fonts.app_grid_label.bold ?? false
                                    style: grid.looks.label_shadow_color !== undefined ? Text.Raised : Text.Normal
                                    styleColor: ThemeValues.color(grid.looks.label_shadow_color ?? "#00000000")
                                }

                                MouseArea {
                                    id: fPress
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    preventStealing: true
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: fCell.iconSz + 20
                                    height: fCell.labelBase + 6
                                    property real px: 0
                                    property real py: 0
                                    property bool wasDragged: false
                                    readonly property bool dragging: grid.folderDraggedEntry !== null
                                        && grid.folderDraggedEntry.id === fCell.modelData.id

                                    onPressed: mouse => {
                                        px = mouse.x
                                        py = mouse.y
                                        wasDragged = false
                                        if (mouse.button === Qt.RightButton) {
                                            const pt = mapToItem(null, mouse.x, mouse.y)
                                            grid.openMenu(fCell.modelData, pt.x, pt.y)
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (!pressed) {
                                            return
                                        }
                                        if (!dragging && Math.hypot(mouse.x - px, mouse.y - py) < 8) {
                                            return
                                        }
                                        grid.folderDraggedEntry = fCell.modelData
                                        wasDragged = true
                                        const ptContent = mapToItem(content, mouse.x, mouse.y)
                                        const ptPanel = mapToItem(folderPanel, mouse.x, mouse.y)
                                        grid.folderDragX = ptContent.x
                                        grid.folderDragY = ptContent.y
                                        const outside = ptPanel.x < -12 || ptPanel.x > folderPanel.width + 12
                                            || ptPanel.y < -12 || ptPanel.y > folderPanel.height + 12
                                        grid.folderDragOutside = outside
                                        if (outside) {
                                            grid.folderDropIndex = -1
                                        } else {
                                            const ptGrid = mapToItem(folderGrid, mouse.x, mouse.y)
                                            const col = Math.max(0, Math.min(folderOverlay.folderCols - 1, Math.floor(ptGrid.x / folderOverlay.cellW)))
                                            const row = Math.max(0, Math.min(folderOverlay.folderRows - 1, Math.floor(ptGrid.y / folderOverlay.cellH)))
                                            const maxIdx = Math.max(0, (grid.openFolder?.entries.length ?? 1) - 1)
                                            grid.folderDropIndex = Math.max(0, Math.min(maxIdx, row * folderOverlay.folderCols + col))
                                        }
                                    }
                                    onReleased: grid.finishFolderDrag()
                                    onPressedChanged: {
                                        if (!pressed && dragging) {
                                            grid.finishFolderDrag()
                                        }
                                    }
                                    onCanceled: {
                                        if (dragging) {
                                            grid.finishFolderDrag()
                                        }
                                    }
                                    onClicked: mouse => {
                                        if (wasDragged || mouse.button === Qt.RightButton) {
                                            return
                                        }
                                        StartProgram.start(Quickshell, fCell.modelData, null)
                                        grid.close()
                                    }
                                }
                            }
                        }
                        }
                    }
                }

                // Floating ghost while dragging an app inside/out of a folder.
                Image {
                    visible: grid.folderDraggedEntry !== null
                    x: grid.folderDragX - width / 2
                    y: grid.folderDragY - height / 2
                    width: Math.round(grid.scaledIconSize * 0.92)
                    height: width
                    sourceSize: Qt.size(width, height)
                    source: grid.folderDraggedEntry !== null ? grid.iconFor(grid.folderDraggedEntry) : ""
                    scale: 1.08
                    opacity: 0.92
                }
            }

            // --- The search field ---------------------------------------------

            Item {
                id: searchBox
                visible: grid.openFolder === null && (grid.showSearchBar || grid.searchEngaged || grid.isSearching)
                width: grid.searchLooks.width ?? 240
                height: grid.searchLooks.height ?? 28
                x: Math.round((content.width - width) / 2)
                y: grid.searchLooks.top ?? 24

                Fill {
                    anchors.fill: parent
                    fill: grid.searchLooks.background ?? ({ color: "#00000040", radius: 6 })
                    themeDirectory: grid.themeDirectory
                }

                // Centered magnifying glass + "Search" placeholder (hides when clicked or typing starts).
                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    visible: !grid.searchEngaged && searchField.text === ""

                    Image {
                        visible: grid.searchLooks.icon !== undefined
                        width: 13
                        height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        fillMode: Image.PreserveAspectFit
                        opacity: 0.72
                        source: grid.searchLooks.icon !== undefined
                            ? "file://" + grid.themeDirectory + "/" + grid.searchLooks.icon : ""
                    }
                    Item {
                        visible: grid.searchLooks.icon === undefined
                        width: 13
                        height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: 0.72

                        Rectangle {
                            x: 1
                            y: 1
                            width: 8.5
                            height: 8.5
                            radius: width / 2
                            color: "transparent"
                            border.width: 1.5
                            border.color: ThemeValues.color(grid.searchLooks.text_color ?? "#ffffff")
                        }
                        Rectangle {
                            x: 8.2
                            y: 9.2
                            width: 4.5
                            height: 1.5
                            radius: 0.75
                            rotation: 45
                            transformOrigin: Item.Left
                            color: ThemeValues.color(grid.searchLooks.text_color ?? "#ffffff")
                        }
                    }
                    Text {
                        text: qsTr("Search")
                        anchors.verticalCenter: parent.verticalCenter
                        color: ThemeValues.color(grid.searchLooks.text_color ?? "#ffffff")
                        opacity: 0.72
                        font.family: grid.theme.fonts.interface.family
                        font.pixelSize: grid.theme.fonts.interface.size
                    }
                }

                TextInput {
                    id: searchField
                    x: 10
                    width: parent.width - 20
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    focus: true
                    color: ThemeValues.color(grid.searchLooks.text_color ?? "#ffffff")
                    font.family: grid.theme.fonts.interface.family
                    font.pixelSize: grid.theme.fonts.interface.size
                    onTextChanged: {
                        if (text !== "") {
                            grid.searchEngaged = true
                        }
                        grid.jumpToPage(0)
                    }

                    Keys.onEscapePressed: {
                        if (grid.openFolderId !== "") {
                            grid.openFolderId = ""
                        } else if (text !== "") {
                            text = ""
                            grid.searchEngaged = false
                        } else if (grid.searchEngaged) {
                            grid.searchEngaged = false
                        } else {
                            grid.close()
                        }
                    }
                    onAccepted: {
                        if (grid.applications.length === 1) {
                            StartProgram.start(Quickshell, grid.applications[0], null)
                            grid.close()
                        }
                    }
                    Keys.onPressed: event => {
                        if (text !== "" || grid.openFolder !== null) {
                            return
                        }
                        if (event.key === Qt.Key_Left) {
                            grid.turnPage(-1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Right) {
                            grid.turnPage(1)
                            event.accepted = true
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        grid.searchEngaged = true
                        searchField.forceActiveFocus()
                    }
                }
            }

            // --- The page dots --------------------------------------------------

            Row {
                visible: grid.pageCount > 1 && grid.openFolder === null
                readonly property real dotSize: grid.dotLooks.size ?? 8
                spacing: (grid.dotLooks.pitch ?? 16) - dotSize
                x: Math.round((content.width - width) / 2)
                y: content.height - (grid.dotLooks.center_above_bottom ?? 40) - dotSize / 2

                Repeater {
                    model: grid.pageCount

                    Rectangle {
                        required property int index
                        width: parent.dotSize
                        height: parent.dotSize
                        radius: width / 2
                        color: ThemeValues.color(index === grid.page
                            ? (grid.dotLooks.color ?? "#ffffff")
                            : (grid.dotLooks.other_color ?? "#ffffff50"))

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            onClicked: grid.slideToPage(parent.index)
                        }
                    }
                }
            }
        }
    }

    onOpenChanged: {
        if (open) {
            searchField.forceActiveFocus()
            holdingBack = true
            holdLimit.restart()
        } else {
            warmUp()
        }
    }

    // --- A program's menu (secondary click) ---------------------------------

    readonly property var words: (settings.config.app_grid ?? ({}))
    property var menuEntry: null
    readonly property int openId: 1
    readonly property int keepId: 2
    readonly property int hideId: 3

    function openMenu(entry, screenX, screenY) {
        menuEntry = entry
        programMenu.menuX = screenX
        programMenu.menuY = screenY
        const items = [
            { id: openId, label: words.open_label ?? "Open", enabled: true, separator: false,
              checkable: false, checked: false, shortcut: [], children: [] }
        ]
        if (dock !== null) {
            items.push({ id: 0, label: "", enabled: false, separator: true,
                         checkable: false, checked: false, shortcut: [], children: [] })
            items.push({ id: keepId, label: words.keep_in_dock_label ?? "Keep in Dock", enabled: true,
                         separator: false, checkable: true, checked: dock.keeps(entry.id), shortcut: [], children: [] })
        }
        items.push({ id: 0, label: "", enabled: false, separator: true,
                     checkable: false, checked: false, shortcut: [], children: [] })
        items.push({ id: hideId, label: words.hide_label ?? ("Hide from " + (settings.theme.app_grid?.title ?? "the App Grid")), enabled: true,
                     separator: false, checkable: false, checked: false, shortcut: [], children: [] })
        programMenu.items = items
        programMenu.open = true
    }

    MenuOverlay {
        id: programMenu
        screen: grid.screen
        settings: grid.settings
        onDismissed: open = false
        onChosen: id => {
            open = false
            const entry = grid.menuEntry
            if (entry === null) {
                return
            }
            if (id === grid.openId) {
                StartProgram.start(Quickshell, entry, null)
                grid.close()
            } else if (id === grid.keepId) {
                grid.dock.setKept(entry.id, !grid.dock.keeps(entry.id))
            } else if (id === grid.hideId) {
                const hidden = grid.choices.value("app_grid", "hidden") ?? []
                grid.choices.set("app_grid", "hidden", hidden.concat([entry.id]))
            }
        }
    }
}
