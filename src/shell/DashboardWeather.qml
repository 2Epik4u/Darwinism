import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 244
    height: 168

    property var widgetConfig: ({ city: "San Francisco", lat: 37.7749, lon: -122.4194 })
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property bool flipped: false
    property string tempText: "--°"
    property string descText: "Loading..."
    property string rangeText: ""
    property string iconText: "⛅"

    function weatherDesc(code) {
        if (code === 0) return { label: "Clear", icon: "☀️" }
        if (code <= 3) return { label: "Partly Cloudy", icon: "⛅" }
        if (code <= 48) return { label: "Fog", icon: "🌫️" }
        if (code <= 67) return { label: "Rain", icon: "🌧️" }
        if (code <= 77) return { label: "Snow", icon: "❄️" }
        if (code <= 82) return { label: "Showers", icon: "🌦️" }
        return { label: "Storm", icon: "⛈️" }
    }

    function fetchWeather() {
        const lat = widgetConfig.lat ?? 37.7749
        const lon = widgetConfig.lon ?? -122.4194
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    const data = JSON.parse(xhr.responseText)
                    const cur = data.current
                    const daily = data.daily
                    if (cur) {
                        tempText = Math.round(cur.temperature_2m) + "°"
                        const info = weatherDesc(cur.weather_code)
                        descText = info.label
                        iconText = info.icon
                    }
                    if (daily && daily.temperature_2m_max && daily.temperature_2m_min) {
                        rangeText = "H:" + Math.round(daily.temperature_2m_max[0]) + "°  L:" + Math.round(daily.temperature_2m_min[0]) + "°"
                    }
                } catch (e) {
                    descText = "Unavailable"
                }
            } else if (xhr.readyState === XMLHttpRequest.DONE) {
                descText = "Offline"
            }
        }
        xhr.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=" + lat + "&longitude=" + lon
                 + "&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&timezone=auto")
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

    Rectangle {
        anchors.fill: parent
        radius: 16
        gradient: Gradient {
            GradientStop { position: 0.0; color: ThemeValues.color(root.isSeaLion ? "#275b9cf2" : "#1c3b66d9") }
            GradientStop { position: 1.0; color: ThemeValues.color(root.isSeaLion ? "#163560f2" : "#0e1d36d9") }
        }
        border.color: ThemeValues.color("#ffffff30")
        border.width: 1

        // Front
        Item {
            anchors.fill: parent
            anchors.margins: 14
            visible: !root.flipped

            Column {
                anchors.left: parent.left
                anchors.top: parent.top
                spacing: 2

                Text {
                    text: widgetConfig.city ?? "San Francisco"
                    color: "#ffffff"
                    font.pixelSize: 15
                    font.bold: true
                }
                Text {
                    text: root.descText
                    color: ThemeValues.color("#ffffffcc")
                    font.pixelSize: 12
                }
            }

            Text {
                anchors.right: parent.right
                anchors.top: parent.top
                text: root.iconText
                font.pixelSize: 36
            }

            Text {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                text: root.tempText
                color: "#ffffff"
                font.pixelSize: 42
                font.weight: Font.Light
            }

            Text {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                text: root.rangeText
                color: ThemeValues.color("#ffffffdd")
                font.pixelSize: 12
            }
        }

        // Back: city search
        Column {
            visible: root.flipped
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 10

            Text {
                text: "City Name:"
                color: "#ffffff"
                font.pixelSize: 12
                font.bold: true
            }

            Rectangle {
                width: parent.width
                height: 28
                radius: 6
                color: "#ffffff"
                TextInput {
                    id: cityInput
                    anchors.fill: parent
                    anchors.margins: 6
                    text: widgetConfig.city ?? ""
                    color: "#1c1c1e"
                    font.pixelSize: 12
                    onAccepted: root.searchCity(text)
                }
            }

            Rectangle {
                width: 80
                height: 24
                radius: 6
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

        // Info flip button
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 6
            width: 16
            height: 16
            radius: 8
            color: ThemeValues.color(infoMouse.containsMouse ? "#ffffff40" : "#ffffff20")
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
