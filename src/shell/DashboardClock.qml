import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 176
    height: 196

    property var widgetConfig: ({ tzOffset: 0, city: "Local" })
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property bool flipped: false
    property date now: new Date()

    readonly property var cities: [
        { city: "Local", tzOffset: 0, local: true },
        { city: "San Francisco", tzOffset: -8, local: false },
        { city: "New York", tzOffset: -5, local: false },
        { city: "London", tzOffset: 0, local: false },
        { city: "Paris", tzOffset: 1, local: false },
        { city: "Yerevan", tzOffset: 4, local: false },
        { city: "Tokyo", tzOffset: 9, local: false }
    ]

    function cityDate() {
        const d = root.now
        if (widgetConfig.city === "Local" || widgetConfig.city === undefined) {
            return d
        }
        const utcMs = d.getTime() + d.getTimezoneOffset() * 60000
        return new Date(utcMs + (widgetConfig.tzOffset ?? 0) * 3600000)
    }

    Timer {
        interval: 1000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = new Date()
            face.requestPaint()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: ThemeValues.color(root.isSeaLion ? "#222428f0" : "#1c1c20cc")
        border.color: ThemeValues.color("#ffffff28")
        border.width: 1

        // Front: analog clock face + city label
        Item {
            anchors.fill: parent
            visible: !root.flipped

            Canvas {
                id: face
                width: 140
                height: 140
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 14

                onPaint: {
                    const ctx = getContext("2d")
                    const w = width, h = height, r = w / 2 - 4
                    const cx = w / 2, cy = h / 2
                    ctx.clearRect(0, 0, w, h)

                    const d = root.cityDate()
                    const hr = d.getHours()
                    const isNight = hr < 6 || hr >= 18

                    // Dial face
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.fillStyle = isNight ? "#1b1c20" : "#f5f5f7"
                    ctx.fill()
                    ctx.lineWidth = 3
                    ctx.strokeStyle = "#8e8e93"
                    ctx.stroke()

                    // Hour ticks
                    for (let i = 0; i < 12; i++) {
                        const a = (i * Math.PI) / 6
                        const inner = i % 3 === 0 ? r - 12 : r - 7
                        ctx.beginPath()
                        ctx.moveTo(cx + Math.sin(a) * inner, cy - Math.cos(a) * inner)
                        ctx.lineTo(cx + Math.sin(a) * (r - 3), cy - Math.cos(a) * (r - 3))
                        ctx.lineWidth = i % 3 === 0 ? 2.2 : 1.2
                        ctx.strokeStyle = isNight ? "#e5e5ea" : "#1d1d1f"
                        ctx.stroke()
                    }

                    const sec = d.getSeconds()
                    const min = d.getMinutes() + sec / 60
                    const hour = (hr % 12) + min / 60

                    // Hour hand
                    const ha = (hour * Math.PI) / 6
                    ctx.beginPath()
                    ctx.moveTo(cx, cy)
                    ctx.lineTo(cx + Math.sin(ha) * (r * 0.52), cy - Math.cos(ha) * (r * 0.52))
                    ctx.lineWidth = 3.5
                    ctx.lineCap = "round"
                    ctx.strokeStyle = isNight ? "#ffffff" : "#1d1d1f"
                    ctx.stroke()

                    // Minute hand
                    const ma = (min * Math.PI) / 30
                    ctx.beginPath()
                    ctx.moveTo(cx, cy)
                    ctx.lineTo(cx + Math.sin(ma) * (r * 0.76), cy - Math.cos(ma) * (r * 0.76))
                    ctx.lineWidth = 2.4
                    ctx.strokeStyle = isNight ? "#ffffff" : "#1d1d1f"
                    ctx.stroke()

                    // Second hand
                    const sa = (sec * Math.PI) / 30
                    ctx.beginPath()
                    ctx.moveTo(cx, cy)
                    ctx.lineTo(cx + Math.sin(sa) * (r * 0.82), cy - Math.cos(sa) * (r * 0.82))
                    ctx.lineWidth = 1.2
                    ctx.strokeStyle = "#ff3b30"
                    ctx.stroke()

                    // Center cap
                    ctx.beginPath()
                    ctx.arc(cx, cy, 3.5, 0, Math.PI * 2)
                    ctx.fillStyle = "#ff3b30"
                    ctx.fill()
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                anchors.horizontalCenter: parent.horizontalCenter
                text: (widgetConfig.city ?? "Local") + "  " + Qt.formatTime(root.cityDate(), "hh:mm")
                color: "#f2f2f7"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        // Back: city/timezone selector
        Column {
            visible: root.flipped
            anchors.fill: parent
            anchors.margins: 12
            spacing: 4

            Text {
                text: "City"
                color: ThemeValues.color("#ffffffcc")
                font.pixelSize: 11
                font.bold: true
            }

            Repeater {
                model: root.cities
                Rectangle {
                    required property var modelData
                    width: parent.width
                    height: 20
                    radius: 4
                    color: (widgetConfig.city ?? "Local") === modelData.city ? "#0a84ff" : "transparent"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        text: modelData.city
                        color: "#ffffff"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.configChanged({ city: modelData.city, tzOffset: modelData.tzOffset })
                            root.flipped = false
                            face.requestPaint()
                        }
                    }
                }
            }
        }

        // Info flip button
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6
            width: 16
            height: 16
            radius: 8
            color: ThemeValues.color(infoMouse.containsMouse ? "#ffffff40" : "#ffffff18")
            Text {
                anchors.centerIn: parent
                text: "i"
                color: "#ffffff"
                font.pixelSize: 10
                font.italic: true
                font.bold: true
            }
            MouseArea {
                id: infoMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.flipped = !root.flipped
            }
        }
    }
}
