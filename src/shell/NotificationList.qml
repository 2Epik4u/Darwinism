// The list of past notifications: a panel at the screen's side, grouped by
// program, holding those whose banners went unanswered. `toggle()` opens and
// closes it; Banners.qml keeps the notifications. Theme:
// [notifications.list], [animation.notification_list]; wording: the
// config's [notifications].
//
// It comes in one of two ways. With "slide", the list slides in over the
// desktop. With "push", it lies still at the screen's edge and the desktop
// slides off it, as on OS X 10.9: the compositor moves the desktop's picture,
// icons and windows aside (src/compositor/desktop-aside), and here the list
// is uncovered in step, while the menu bar and dock stay where they are.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Shell.Native
import "ThemeValues.js" as ThemeValues

PanelWindow {
    id: list

    IconSource {
        id: themeIcons
    }

    required property var settings
    required property var banners
    property var choices: null

    property var classic: null
    readonly property string topSlotSource: classic !== null && classic.notificationCenter
        ? "file://" + classic.directory + "/NotificationTop.qml"
        : ""

    readonly property var theme: settings.theme
    readonly property var themeLooks: (theme.notifications ?? ({})).list ?? ({})
    readonly property var looks: classic !== null && classic.notificationCenter
        ? Object.assign({}, themeLooks, classic.listLooks)
        : themeLooks
    readonly property var words: settings.config.notifications ?? ({})
    readonly property string themeDirectory: settings.theme_directory

    readonly property var motion: (theme.animation ?? ({})).notification_list ?? ({ kind: "none" })
    readonly property bool isMojaveStyle: !pushes && !(classic !== null && classic.notificationCenter)
    readonly property bool isDark: themeDirectory.toLowerCase().includes("-dark") || (theme.theme?.dark ?? false)
    readonly property real panelWidth: isMojaveStyle ? Math.max(looks.width ?? 320, 360) : (looks.width ?? 300)
    readonly property bool roundedCards:
        (choices?.value("notifications", "sidebar_style") ?? words.sidebar_style ?? "rounded") !== "square"
    property string activeTab: "today"

    property bool open: false
    function toggle() {
        open = !open
    }

    readonly property bool pushes: motion.kind === "push"
    DesktopAside {
        id: desktopAside
        // A press on the desktop beside the list brings it home.
        onPressed: screenName => {
            if (screenName === list.screen.name) {
                list.open = false
            }
        }
    }
    onOpenChanged: {
        if (pushes) {
            desktopAside.move(screen.name, open ? -width : 0,
                              motion.duration_ms ?? 200, motion.curve ?? "ease-in-out")
        }
    }

    property bool scrubbing: false
    property real scrubProgress: 0
    property real scrubPeak: 0
    property real scrubMin: 1
    property real shown: scrubbing ? scrubProgress : (open ? 1 : 0)
    Behavior on shown {
        enabled: !list.scrubbing
        NumberAnimation {
            duration: list.motion.kind === "none" ? 0 : (list.motion.duration_ms ?? 200)
            easing.type: ThemeValues.easing(list.motion.curve)
        }
    }
    readonly property bool showing: shown > 0 || scrubbing

    function fingerDeltaX(event) {
        const px = event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x * 0.5
        const py = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y * 0.5
        if (Math.abs(px) <= Math.abs(py) || px === 0) {
            return 0
        }
        return px
    }

    function beginScrub(initialProgress) {
        scrubProgress = initialProgress
        scrubPeak = initialProgress
        scrubMin = initialProgress
        scrubbing = true
    }

    function stepScrub(pixelDeltaX) {
        scrubProgress = Math.max(0, Math.min(1, scrubProgress - pixelDeltaX / list.panelWidth))
        scrubPeak = Math.max(scrubPeak, scrubProgress)
        scrubMin = Math.min(scrubMin, scrubProgress)
    }

    function endScrub() {
        if (!scrubbing) {
            return
        }
        if (!open) {
            const reversed = (scrubPeak - scrubProgress) > 0.08
            open = !reversed && scrubProgress >= 0.25
        } else {
            const reversed = (scrubProgress - scrubMin) > 0.08
            open = reversed || scrubProgress > 0.75
        }
        scrubbing = false
    }

    Timer {
        id: scrubQuiet
        interval: 120
        onTriggered: list.endScrub()
    }
    // Pushed aside, the desktop uncovers the list from the first frame of its
    // slide, so the list's window is kept made, drawing nothing and letting
    // the pointer through while the list is shut: made as the slide began,
    // its first frame came a tenth of a second late, and the desktop
    // uncovered the bare screen until then.
    visible: (showing || pushes) && keepShown.canShow
    KeepShown {
        id: keepShown
        target: list
    }
    mask: Region {
        item: shownPart
    }

    // Ignores reserved room (or it would end above the dock); shell.qml keeps
    // the dock in front of it while it shows.
    anchors {
        top: true
        bottom: true
        right: true
    }
    margins.top: theme.panel?.height ?? 0
    implicitWidth: list.panelWidth
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "desktop-notifications"
    WlrLayershell.layer: list.showing && list.isMojaveStyle ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: list.open && list.isMojaveStyle ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    // [{ name, icon, notifications }], one per program.
    readonly property var sections: {
        const byProgram = []
        for (const notification of banners.kept) {
            let section = byProgram.find(other => other.name === notification.appName)
            if (section === undefined) {
                section = { name: notification.appName, icon: notification.appIcon, notifications: [] }
                byProgram.push(section)
            }
            section.notifications.push(notification)
        }
        return byProgram
    }

    function ago(moment, now) {
        const minutes = Math.floor((now - moment) / 60000)
        if (minutes < 1) {
            return words.time_now ?? "now"
        }
        if (minutes < 60) {
            return (words.time_minutes ?? "%1m ago").arg(minutes)
        }
        return (words.time_hours ?? "%1h ago").arg(Math.floor(minutes / 60))
    }
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    component ListText: Text {
        color: ThemeValues.color(list.looks.text_color ?? "#ffffff")
        font.family: list.theme.fonts.notification_list.family
        font.pixelSize: list.theme.fonts.notification_list.size
        elide: Text.ElideRight
    }

    Keys.onEscapePressed: list.open = false

    // The part of the list in view, from its inner edge to the screen's.
    // Sliding, the whole list moves with it; pushed aside, the desktop's
    // edge uncovers a list that stays put.
    Item {
        id: shownPart
        // Whole points, as the desktop moves, so no seam opens between them.
        x: parent.width - list.panelWidth + Math.round((1 - list.shown) * list.panelWidth)
        width: list.panelWidth - Math.round((1 - list.shown) * list.panelWidth)
        height: parent.height
        clip: list.pushes

        Item {
            id: slab
            x: list.pushes ? -(list.panelWidth - shownPart.width) : 0
            width: list.panelWidth
            height: parent.height

            WheelHandler {
                enabled: list.open && list.isMojaveStyle
                grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromAnything
                onWheel: event => {
                    const dx = list.fingerDeltaX(event)
                    if (dx === 0) {
                        return
                    }
                    if (!list.scrubbing) {
                        if (dx <= 0) {
                            return
                        }
                        list.beginScrub(1)
                    }
                    list.stepScrub(dx)
                    if (event.phase === Qt.ScrollEnd) {
                        scrubQuiet.stop()
                        list.endScrub()
                    } else {
                        scrubQuiet.restart()
                    }
                    event.accepted = true
                }
            }

            Fill {
                anchors.fill: parent
                fill: list.looks.background ?? ({ color: "#303030" })
                themeDirectory: list.themeDirectory
            }

            // Yosemite-Mojave segmented tabs ("Today" | "Notifications")
            Item {
                id: tabHeader
                visible: list.isMojaveStyle
                width: parent.width
                height: visible ? 48 : 0

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 36
                    height: 26
                    radius: 6
                    color: ThemeValues.color(list.isDark ? "#ffffff1a" : "#00000018")
                    border.color: ThemeValues.color(list.isDark ? "#ffffff20" : "#00000014")
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.margins: 2

                        Repeater {
                            model: [
                                { id: "today", label: "Today" },
                                { id: "notifications", label: "Notifications" }
                            ]

                            Rectangle {
                                required property var modelData
                                readonly property bool selected: list.activeTab === modelData.id
                                width: (parent.width) / 2
                                height: parent.height
                                radius: 5
                                color: selected
                                    ? ThemeValues.color(list.isDark ? "#ffffff3c" : "#ffffffeb")
                                    : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: selected
                                        ? (list.isDark ? "#ffffff" : "#1d1d1f")
                                        : ThemeValues.color(list.isDark ? "#ffffffc8" : "#1d1d1fb0")
                                    font.family: list.theme.fonts.notification_list.family
                                    font.pixelSize: 12
                                    font.weight: selected ? Font.Medium : Font.Normal
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: list.activeTab = modelData.id
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: ThemeValues.color(list.isDark ? "#ffffff1c" : "#00000018")
                }
            }

            NotificationToday {
                visible: list.isMojaveStyle && list.activeTab === "today"
                anchors.top: tabHeader.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                list: list
                banners: list.banners
                isDark: list.isDark
            }

            ListText {
                visible: (!list.isMojaveStyle || list.activeTab === "notifications") && list.sections.length === 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: (list.looks.empty_text_top ?? 280) + topSlot.height
                text: list.words.none_label ?? "No notifications"
                font.bold: true
            }

            Flickable {
                anchors.top: tabHeader.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                contentHeight: column.height
                clip: true
                visible: (!list.isMojaveStyle || list.activeTab === "notifications")
                         && (list.sections.length > 0 || list.topSlotSource !== "")

                TrackpadScroll {}

                Column {
                    id: column
                    width: parent.width
                    spacing: list.isMojaveStyle && list.roundedCards ? 10 : 0

                    Loader {
                        id: topSlot
                        width: parent.width
                        active: list.topSlotSource !== ""
                        visible: active && status === Loader.Ready
                        height: visible
                            ? (list.looks.top_slot_height
                               ?? list.classic?.looks?.notification_list_top_height
                               ?? item?.implicitHeight ?? 0)
                            : 0
                        onLoaded: {
                            const given = {
                                list: () => list,
                                extension: () => list.classic?.asExtension ?? null,
                                background: () => list.classic,
                                theme: () => list.theme,
                                looks: () => list.looks,
                                themeDirectory: () => list.themeDirectory,
                                open: () => list.open
                            }
                            for (const key in given) {
                                if (key in item) {
                                    item[key] = Qt.binding(given[key])
                                }
                            }
                        }
                        source: list.topSlotSource
                        onStatusChanged: {
                            if (status === Loader.Error) {
                                console.warn("notifications: Classic could not fill the top of the list (messages above).")
                            }
                        }
                    }

                    Item {
                        visible: list.sections.length > 0 && (list.looks.show_heading ?? true)
                        width: parent.width
                        height: visible ? (list.looks.heading_height ?? 22) : 0
                        ListText {
                            x: list.looks.text_left ?? 30
                            anchors.verticalCenter: parent.verticalCenter
                            text: list.words.list_title ?? "Notifications"
                            color: ThemeValues.color(list.looks.heading_color ?? list.looks.text_color ?? "#ffffff")
                            font.pixelSize: list.theme.fonts.notification_list_heading.size
                            font.bold: list.theme.fonts.notification_list_heading.bold ?? true
                        }
                        // Takes every notification away at once.
                        ListText {
                            anchors.right: parent.right
                            anchors.rightMargin: list.looks.time_right ?? 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: list.words.clear_all_label ?? "Clear All"
                            color: ThemeValues.color(list.looks.heading_color ?? list.looks.text_color ?? "#ffffff")
                            opacity: clearAll.pressed ? 0.5 : (clearAll.containsMouse ? 1 : 0.8)
                            font.underline: clearAll.containsMouse
                            MouseArea {
                                id: clearAll
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                onClicked: list.banners.dismissAll()
                            }
                        }
                    }

                    Repeater {
                        model: list.sections

                        Item {
                            id: sectionWrap
                            required property var modelData
                            readonly property bool cardMode: list.isMojaveStyle && list.roundedCards
                            width: column.width
                            height: section.height + (cardMode ? 2 : 0)

                            Rectangle {
                                visible: sectionWrap.cardMode
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                radius: 10
                                color: ThemeValues.color(list.isDark ? "#ffffff14" : "#ffffffc8")
                                border.color: ThemeValues.color(list.isDark ? "#ffffff20" : "#00000014")
                                border.width: 1
                            }

                            Column {
                                id: section
                                property var modelData: sectionWrap.modelData
                                x: sectionWrap.cardMode ? 12 : 0
                                width: column.width - (sectionWrap.cardMode ? 24 : 0)

                            Item {
                                width: parent.width
                                height: list.looks.section_height ?? 24
                                Fill {
                                    visible: !sectionWrap.cardMode
                                    anchors.fill: parent
                                    fill: list.looks.section_background ?? ({ color: "#00000040" })
                                    themeDirectory: list.themeDirectory
                                }
                                Image {
                                    x: list.looks.icon_left ?? 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16
                                    height: 16
                                    sourceSize: Qt.size(16, 16)
                                    source: section.modelData.icon !== "" ? themeIcons.find(section.modelData.icon) : ""
                                }
                                ListText {
                                    x: list.looks.text_left ?? 30
                                    width: parent.width - x - 40
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: section.modelData.name
                                    font.pixelSize: list.theme.fonts.notification_list_heading.size
                                    font.bold: list.theme.fonts.notification_list_heading.bold ?? true
                                }
                                Item {
                                    id: closeButton
                                    visible: !sectionWrap.cardMode || section.modelData.notifications.length > 1
                                    readonly property var picture: list.looks.close_image
                                    width: 24
                                    height: parent.height
                                    x: parent.width - width - (list.looks.close_right ?? 6)
                                    Image {
                                        visible: closeButton.picture !== undefined
                                        anchors.centerIn: parent
                                        source: closeButton.picture !== undefined
                                            ? "file://" + list.themeDirectory + "/"
                                              + (closeArea.pressed ? (list.looks.close_pressed_image ?? closeButton.picture)
                                                                   : closeButton.picture)
                                            : ""
                                    }
                                    ListText {
                                        visible: closeButton.picture === undefined
                                        anchors.centerIn: parent
                                        text: "×"
                                        opacity: closeArea.pressed ? 0.5 : 1
                                    }
                                    MouseArea {
                                        id: closeArea
                                        anchors.fill: parent
                                        onClicked: list.banners.dismissProgram(section.modelData.name)
                                    }
                                }
                            }

                            Repeater {
                                model: section.modelData.notifications

                                Item {
                                    id: entry
                                    required property var modelData
                                    required property int index
                                    width: section.width
                                    height: body.y + (body.text !== "" ? body.height : 0)
                                            + (list.looks.entry_bottom_padding ?? 6)

                                    Rectangle {
                                        visible: list.looks.divider_color !== undefined
                                                 && (!sectionWrap.cardMode || entry.index < section.modelData.notifications.length - 1)
                                        anchors.bottom: parent.bottom
                                        width: parent.width
                                        height: 1
                                        color: ThemeValues.color(list.looks.divider_color)
                                    }
                                    Image {
                                        visible: list.looks.unread_image !== undefined
                                        x: list.looks.unread_left ?? 12
                                        y: list.looks.unread_top ?? 8
                                        source: visible ? "file://" + list.themeDirectory + "/" + list.looks.unread_image : ""
                                    }
                                    ListText {
                                        id: title
                                        x: list.looks.text_left ?? 30
                                        y: list.looks.title_top ?? 2
                                        width: parent.width - x - 60
                                        text: entry.modelData.summary
                                        font.bold: true
                                    }
                                    ListText {
                                        // Under the pointer, the time gives way to a close button.
                                        visible: !entryHover.hovered
                                        anchors.right: parent.right
                                        anchors.rightMargin: list.looks.time_right ?? 10
                                        y: (list.looks.title_top ?? 2) + 3
                                        text: list.ago(list.banners.arrivedAt(entry.modelData), clock.date.getTime())
                                        font.pixelSize: list.theme.fonts.notification_list_time.size
                                        font.bold: list.theme.fonts.notification_list_time.bold ?? true
                                    }
                                    ListText {
                                        id: body
                                        x: title.x
                                        y: title.y + (list.looks.line_height ?? 17)
                                        width: parent.width - x - (list.looks.time_right ?? 10)
                                        text: entry.modelData.body
                                        wrapMode: Text.WordWrap
                                        maximumLineCount: 3
                                        lineHeightMode: Text.FixedHeight
                                        lineHeight: list.looks.line_height ?? 17
                                    }
                                    HoverHandler {
                                        id: entryHover
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: list.banners.answerKept(entry.modelData)
                                    }
                                    ListText {
                                        visible: entryHover.hovered
                                        anchors.right: parent.right
                                        anchors.rightMargin: list.looks.time_right ?? 10
                                        y: list.looks.title_top ?? 2
                                        text: "×"
                                        font.bold: true
                                        opacity: entryClose.pressed ? 0.5 : 1
                                        MouseArea {
                                            id: entryClose
                                            anchors.fill: parent
                                            anchors.margins: -6
                                            onClicked: list.banners.dismiss(entry.modelData)
                                        }
                                    }
                                }
                            }
                            }
                        }
                    }
                }
            }
        }

        // An optional shadow along the inner edge, colours listed from the
        // edge inwards: the desktop's own, when it slides aside.
        Row {
            Repeater {
                model: list.looks.edge_shadow ?? []
                Rectangle {
                    required property string modelData
                    width: 1
                    height: shownPart.height
                    color: ThemeValues.color(modelData)
                }
            }
        }
    }
}
