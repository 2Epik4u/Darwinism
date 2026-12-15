// The "Today" tab inside Yosemite-Mojave Notification Center:
// Do Not Disturb toggle, Calendar (date header + month grid), Calculator, and World Clock.

import QtQuick
import "ThemeValues.js" as ThemeValues

Flickable {
    id: today

    required property var list
    required property var banners
    required property bool isDark

    contentWidth: width
    contentHeight: contentCol.height + 24
    clip: true

    TrackpadScroll {}

    readonly property color fgPrimary: ThemeValues.color(isDark ? "#ffffffeb" : "#1d1d1f")
    readonly property color fgSecondary: ThemeValues.color(isDark ? "#ffffff99" : "#1d1d1f99")
    readonly property color dividerColor: ThemeValues.color(isDark ? "#ffffff1c" : "#00000018")
    readonly property color sectionBg: ThemeValues.color(isDark ? "#ffffff0d" : "#00000008")
    readonly property color cardBorder: ThemeValues.color(isDark ? "#ffffff18" : "#00000012")
    readonly property string fontFamily: list.theme.fonts.notification_list.family

    property date now: new Date()
    Timer {
        interval: 1000
        running: today.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            today.now = new Date()
            clockFace.requestPaint()
        }
    }

    function ordinalSuffix(day) {
        if (day >= 11 && day <= 13) return "th"
        switch (day % 10) {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    Column {
        id: contentCol
        width: today.width
        spacing: 0

        // --- Do Not Disturb ---------------------------------------------------
        Item {
            width: parent.width
            height: 52

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Text {
                    text: "🌙"
                    font.pixelSize: 15
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        text: "Do Not Disturb"
                        color: today.fgPrimary
                        font.family: today.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                    Text {
                        visible: today.banners.doNotDisturb
                        text: "Notifications silenced"
                        color: today.fgSecondary
                        font.family: today.fontFamily
                        font.pixelSize: 11
                    }
                }
            }

            // macOS pill toggle
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 22
                radius: 11
                color: today.banners.doNotDisturb
                    ? "#0a84ff"
                    : ThemeValues.color(today.isDark ? "#ffffff2e" : "#00000024")

                Rectangle {
                    x: today.banners.doNotDisturb ? parent.width - width - 2 : 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 9
                    color: "#ffffff"
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: today.banners.doNotDisturb = !today.banners.doNotDisturb
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: today.dividerColor }

        // --- Calendar (Date Header + Compact Month Grid) ----------------------
        Item {
            id: calendarSection
            width: parent.width
            height: calCol.height + 28

            property int shownYear: today.now.getFullYear()
            property int shownMonth: today.now.getMonth()

            function monthDays() {
                const first = new Date(shownYear, shownMonth, 1)
                const pad = first.getDay()
                const count = new Date(shownYear, shownMonth + 1, 0).getDate()
                const cells = []
                for (let i = 0; i < pad; i++) cells.push(0)
                for (let d = 1; d <= count; d++) cells.push(d)
                while (cells.length % 7 !== 0) cells.push(0)
                return cells
            }

            Column {
                id: calCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 14
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 12

                // Large macOS Today date heading: "Tuesday,\nDecember 15th"
                Text {
                    width: parent.width
                    text: Qt.formatDate(today.now, "dddd") + ",\n"
                          + Qt.formatDate(today.now, "MMMM d") + today.ordinalSuffix(today.now.getDate())
                    color: today.fgPrimary
                    font.family: today.fontFamily
                    font.pixelSize: 26
                    font.weight: Font.Light
                    lineHeight: 1.15
                }

                // Month navigation + grid
                Rectangle {
                    width: parent.width
                    height: monthCol.height + 16
                    radius: 8
                    color: today.sectionBg
                    border.color: today.cardBorder
                    border.width: 1

                    Column {
                        id: monthCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 6

                        Item {
                            width: parent.width
                            height: 20

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: Qt.formatDate(new Date(calendarSection.shownYear, calendarSection.shownMonth, 1), "MMMM yyyy")
                                color: today.fgPrimary
                                font.family: today.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12

                                Text {
                                    text: "‹"
                                    color: today.fgSecondary
                                    font.pixelSize: 16
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (calendarSection.shownMonth === 0) {
                                                calendarSection.shownMonth = 11
                                                calendarSection.shownYear -= 1
                                            } else {
                                                calendarSection.shownMonth -= 1
                                            }
                                        }
                                    }
                                }
                                Text {
                                    text: "›"
                                    color: today.fgSecondary
                                    font.pixelSize: 16
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (calendarSection.shownMonth === 11) {
                                                calendarSection.shownMonth = 0
                                                calendarSection.shownYear += 1
                                            } else {
                                                calendarSection.shownMonth += 1
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            Repeater {
                                model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
                                Text {
                                    required property string modelData
                                    width: monthCol.width / 7
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: today.fgSecondary
                                    font.family: today.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        Grid {
                            columns: 7
                            width: parent.width
                            rowSpacing: 2

                            Repeater {
                                model: calendarSection.monthDays()
                                Item {
                                    required property int modelData
                                    readonly property bool isToday:
                                        modelData > 0
                                        && modelData === today.now.getDate()
                                        && calendarSection.shownMonth === today.now.getMonth()
                                        && calendarSection.shownYear === today.now.getFullYear()
                                    width: monthCol.width / 7
                                    height: 22

                                    Rectangle {
                                        visible: isToday
                                        anchors.centerIn: parent
                                        width: 20
                                        height: 20
                                        radius: 10
                                        color: "#ff3b30"
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData > 0 ? String(modelData) : ""
                                        color: isToday ? "#ffffff" : today.fgPrimary
                                        font.family: today.fontFamily
                                        font.pixelSize: 11
                                        font.bold: isToday
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Calculator Section -----------------------------------------------
        Rectangle {
            width: parent.width
            height: 24
            color: today.sectionBg
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: "Calculator"
                color: today.fgSecondary
                font.family: today.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        Item {
            id: calcSection
            width: parent.width
            height: calcCol.height + 24

            property string display: "0"
            property double stored: 0
            property string op: ""
            property bool clearNext: false

            function press(key) {
                if (key >= "0" && key <= "9") {
                    if (clearNext || display === "0") {
                        display = key
                        clearNext = false
                    } else if (display.length < 12) {
                        display += key
                    }
                    return
                }
                if (key === ".") {
                    if (clearNext) {
                        display = "0."
                        clearNext = false
                    } else if (!display.includes(".")) {
                        display += "."
                    }
                    return
                }
                if (key === "C") {
                    display = "0"
                    stored = 0
                    op = ""
                    clearNext = false
                    return
                }
                if (key === "+/-") {
                    const v = parseFloat(display)
                    if (!isNaN(v) && v !== 0) display = String(-v)
                    return
                }
                if (key === "%") {
                    const v = parseFloat(display)
                    if (!isNaN(v)) display = String(v / 100)
                    return
                }
                if (key === "=") {
                    compute()
                    op = ""
                    clearNext = true
                    return
                }
                if (op !== "" && !clearNext) compute()
                else stored = parseFloat(display)
                op = key
                clearNext = true
            }

            function compute() {
                const cur = parseFloat(display)
                if (isNaN(cur)) return
                let res = cur
                if (op === "+") res = stored + cur
                else if (op === "−") res = stored - cur
                else if (op === "×") res = stored * cur
                else if (op === "÷") res = cur === 0 ? NaN : stored / cur
                stored = res
                display = isNaN(res) ? "Error" : String(Number(res.toPrecision(10)))
            }

            Column {
                id: calcCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 10
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 8

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    text: calcSection.display
                    color: today.fgPrimary
                    font.family: today.fontFamily
                    font.pixelSize: 28
                    font.weight: Font.Light
                    elide: Text.ElideLeft
                }

                Column {
                    width: parent.width
                    spacing: 1

                    readonly property real keyW: (width - 3) / 4

                    Repeater {
                        model: [
                            ["C", "+/-", "%", "÷"],
                            ["7", "8", "9", "×"],
                            ["4", "5", "6", "−"],
                            ["1", "2", "3", "+"],
                            ["0", ".", "="]
                        ]

                        Row {
                            required property var modelData
                            width: parent.width
                            spacing: 1

                            Repeater {
                                model: modelData
                                Rectangle {
                                    required property string modelData
                                    readonly property bool isOp: ["÷", "×", "−", "+", "="].includes(modelData)
                                    readonly property bool isWide: modelData === "0"
                                    width: isWide ? (calcCol.width - 3) / 2 + 1 : (calcCol.width - 3) / 4
                                    height: 36
                                    color: calcKeyMouse.pressed
                                        ? (isOp ? "#cc7a00" : ThemeValues.color(today.isDark ? "#ffffff40" : "#00000030"))
                                        : (isOp ? "#ff9f0a" : ThemeValues.color(today.isDark ? "#ffffff24" : "#00000018"))

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: isOp ? "#ffffff" : today.fgPrimary
                                        font.family: today.fontFamily
                                        font.pixelSize: 14
                                    }
                                    MouseArea {
                                        id: calcKeyMouse
                                        anchors.fill: parent
                                        onClicked: calcSection.press(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- World Clock Section ----------------------------------------------
        Rectangle {
            width: parent.width
            height: 24
            color: today.sectionBg
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: "World Clock"
                color: today.fgSecondary
                font.family: today.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        Item {
            id: clockSection
            width: parent.width
            height: 112

            property int cityIndex: 0
            readonly property var cities: [
                { name: "Local", offset: 0, local: true },
                { name: "Cupertino", offset: -8, local: false },
                { name: "New York", offset: -5, local: false },
                { name: "London", offset: 0, local: false },
                { name: "Yerevan", offset: 4, local: false },
                { name: "Tokyo", offset: 9, local: false }
            ]

            function cityTime() {
                const c = cities[cityIndex]
                if (c.local) return today.now
                const utcMs = today.now.getTime() + today.now.getTimezoneOffset() * 60000
                return new Date(utcMs + c.offset * 3600000)
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Canvas {
                    id: clockFace
                    width: 66
                    height: 66
                    anchors.horizontalCenter: parent.horizontalCenter

                    onPaint: {
                        const ctx = getContext("2d")
                        const w = width, h = height, r = w / 2 - 2
                        const cx = w / 2, cy = h / 2
                        ctx.clearRect(0, 0, w, h)

                        const d = clockSection.cityTime()
                        const hr = d.getHours()
                        const isNight = hr < 6 || hr >= 18

                        ctx.beginPath()
                        ctx.arc(cx, cy, r, 0, Math.PI * 2)
                        ctx.fillStyle = isNight ? "#1b1c20" : "#f5f5f7"
                        ctx.fill()
                        ctx.lineWidth = 2
                        ctx.strokeStyle = "#8e8e93"
                        ctx.stroke()

                        for (let i = 0; i < 12; i++) {
                            const a = (i * Math.PI) / 6
                            const inner = i % 3 === 0 ? r - 6 : r - 4
                            ctx.beginPath()
                            ctx.moveTo(cx + Math.sin(a) * inner, cy - Math.cos(a) * inner)
                            ctx.lineTo(cx + Math.sin(a) * (r - 2), cy - Math.cos(a) * (r - 2))
                            ctx.lineWidth = 1
                            ctx.strokeStyle = isNight ? "#e5e5ea" : "#1d1d1f"
                            ctx.stroke()
                        }

                        const sec = d.getSeconds()
                        const min = d.getMinutes() + sec / 60
                        const hour = (hr % 12) + min / 60

                        const ha = (hour * Math.PI) / 6
                        ctx.beginPath()
                        ctx.moveTo(cx, cy)
                        ctx.lineTo(cx + Math.sin(ha) * (r * 0.5), cy - Math.cos(ha) * (r * 0.5))
                        ctx.lineWidth = 2.2
                        ctx.lineCap = "round"
                        ctx.strokeStyle = isNight ? "#ffffff" : "#1d1d1f"
                        ctx.stroke()

                        const ma = (min * Math.PI) / 30
                        ctx.beginPath()
                        ctx.moveTo(cx, cy)
                        ctx.lineTo(cx + Math.sin(ma) * (r * 0.76), cy - Math.cos(ma) * (r * 0.76))
                        ctx.lineWidth = 1.6
                        ctx.strokeStyle = isNight ? "#ffffff" : "#1d1d1f"
                        ctx.stroke()

                        const sa = (sec * Math.PI) / 30
                        ctx.beginPath()
                        ctx.moveTo(cx, cy)
                        ctx.lineTo(cx + Math.sin(sa) * (r * 0.8), cy - Math.cos(sa) * (r * 0.8))
                        ctx.lineWidth = 1
                        ctx.strokeStyle = "#ff3b30"
                        ctx.stroke()
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: clockSection.cities[clockSection.cityIndex].name
                    color: today.fgSecondary
                    font.family: today.fontFamily
                    font.pixelSize: 12
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(clockSection.cityTime(), "h:mm AP")
                color: today.fgPrimary
                font.family: today.fontFamily
                font.pixelSize: 22
                font.weight: Font.Light
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    clockSection.cityIndex = (clockSection.cityIndex + 1) % clockSection.cities.length
                    clockFace.requestPaint()
                }
            }
        }
    }
}
