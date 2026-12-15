import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 286
    height: 156

    property var widgetConfig: ({ city: "Cupertino", lat: 37.323, lon: -122.032 })
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property bool flipped: false
    property string tempText: "--°"
    property string rangeText: ""
    property string iconText: "⛅"
    property var forecastDays: []

    function weatherIcon(code) {
        if (code === 0) return "☀️"
        if (code <= 3) return "⛅"
        if (code <= 48) return "🌫️"
        if (code <= 67) return "🌧️"
        if (code <= 77) return "❄️"
        if (code <= 82) return "🌦️"
        return "⛈️"
    }

    function dayShort(iso) {
        const parts = iso.split("-")
        if (parts.length !== 3) return ""
        const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
        return Qt.formatDate(d, "ddd").toUpperCase()
    }

    function fetchWeather() {
        const lat = widgetConfig.lat ?? 37.323
        const lon = widgetConfig.lon ?? -122.032
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    const cur = data.current
                    const daily = data.daily
                    if (cur) {
                        tempText = Math.round(cur.temperature_2m) + "°"
                        iconText = weatherIcon(cur.weather_code)
                    }
                    if (daily && daily.temperature_2m_max && daily.temperature_2m_min) {
                        rangeText = "H: " + Math.round(daily.temperature_2m_max[0]) + "°   L: " + Math.round(daily.temperature_2m_min[0]) + "°"
                        const list = []
                        const n = Math.min(6, daily.time.length)
                        for (let i = 0; i < n; i++) {
                            list.push({
                                day: dayShort(daily.time[i]),
                                icon: weatherIcon(daily.weather_code[i]),
                                hi: Math.round(daily.temperature_2m_max[i]) + "°"
                            })
                        }
                        forecastDays = list
                    }
                } catch (e) {}
            }
        }
        xhr.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=" + lat + "&longitude=" + lon
                 + "&current=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto")
        xhr.send()
    }

    function searchCity(name) {
        if (!name || name.trim() === "") return
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    if (data.results && data.results.length > 0) {
                        const hit = data.results[0]
                        root.configChanged({ city: hit.name, lat: hit.latitude, lon: hit.longitude })
                        root.flipped = false
                        Qt.callLater(root.fetchWeather)
                    }
                } catch (e) {}
            }
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(name.trim()) + "&count=1")
        xhr.send()
    }

    Timer {
        interval: 1800000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchWeather()
    }

    // Classic horizontal blue Dashboard Weather card with 6-day forecast strip
    Rectangle {
        anchors.fill: parent
        radius: 12
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#527ba8" }
            GradientStop { position: 0.45; color: "#2c507c" }
            GradientStop { position: 1.0; color: "#1c3658" }
        }
        border.color: ThemeValues.color("#ffffff44")
        border.width: 1

        Item {
            anchors.fill: parent
            anchors.margins: 10
            visible: !root.flipped

            Column {
                anchors.left: parent.left
                anchors.top: parent.top
                spacing: 2
                Text {
                    text: root.rangeText
                    color: ThemeValues.color("#ffffffcc")
                    font.pixelSize: 10
                }
                Text {
                    text: widgetConfig.city ?? "Cupertino"
                    color: "#ffffff"
                    font.pixelSize: 14
                    font.bold: true
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: -4
                text: root.iconText
                font.pixelSize: 40
            }

            Text {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: -4
                text: root.tempText
                color: "#ffffff"
                font.pixelSize: 38
                font.weight: Font.Light
            }

            // 6-day forecast row
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 68
                radius: 7
                color: ThemeValues.color("#00000028")

                Row {
                    anchors.fill: parent
                    anchors.margins: 4

                    Repeater {
                        model: root.forecastDays
                        Column {
                            required property var modelData
                            width: parent.width / Math.max(1, root.forecastDays.length)
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.day
                                color: ThemeValues.color("#ffffffcc")
                                font.pixelSize: 9
                                font.bold: true
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.icon
                                font.pixelSize: 18
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.hi
                                color: "#ffffff"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }
                    }
                }
            }
        }

        // Back: city search
        Column {
            visible: root.flipped
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 8

            Text {
                text: "City Name:"
                color: "#ffffff"
                font.pixelSize: 12
                font.bold: true
            }

            Rectangle {
                width: parent.width
                height: 26
                radius: 5
                color: "#ffffff"
                TextInput {
                    id: cityInput
                    anchors.fill: parent
                    anchors.margins: 5
                    text: widgetConfig.city ?? ""
                    color: "#1c1c1e"
                    font.pixelSize: 12
                    onAccepted: root.searchCity(text)
                }
            }

            Rectangle {
                width: 76
                height: 24
                radius: 5
                color: "#0a84ff"
                Text {
                    anchors.centerIn: parent
                    text: "Set City"
                    color: "#ffffff"
                    font.pixelSize: 11
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.searchCity(cityInput.text)
                }
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 5
            width: 14
            height: 14
            radius: 7
            color: ThemeValues.color(infoMouse.containsMouse ? "#ffffff40" : "#ffffff20")
            Text {
                anchors.centerIn: parent
                text: "i"
                color: "#ffffff"
                font.pixelSize: 9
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
