import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 320
    height: 162

    property var widgetConfig: ({})
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property date today: new Date()
    property int shownYear: today.getFullYear()
    property int shownMonth: today.getMonth()

    function monthDays() {
        const first = new Date(shownYear, shownMonth, 1)
        const startPad = first.getDay()
        const count = new Date(shownYear, shownMonth + 1, 0).getDate()
        const cells = []
        for (let i = 0; i < startPad; i++) cells.push(0)
        for (let d = 1; d <= count; d++) cells.push(d)
        while (cells.length % 7 !== 0) cells.push(0)
        return cells
    }

    // Classic macOS Dashboard white-bordered split flip-card Calendar
    Rectangle {
        anchors.fill: parent
        radius: 10
        color: "#e6e8ec"
        border.color: ThemeValues.color("#00000044")
        border.width: 1

        Row {
            anchors.fill: parent
            anchors.margins: 4
            spacing: 3

            // Left half: big day-of-week + date flip card
            Rectangle {
                width: 138
                height: parent.height
                radius: 7
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#2c2e32" }
                    GradientStop { position: 0.49; color: "#141517" }
                    GradientStop { position: 0.51; color: "#1c1d20" }
                    GradientStop { position: 1.0; color: "#0b0b0c" }
                }
                border.color: ThemeValues.color("#00000060")
                border.width: 1

                Text {
                    anchors.top: parent.top
                    anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(root.today, "dddd")
                    color: "#a8e61d"
                    font.pixelSize: 16
                    font.bold: true
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    text: String(root.today.getDate())
                    color: "#ffffff"
                    font.pixelSize: 82
                    font.bold: true
                    lineHeight: 0.9
                }
            }

            // Right half: month calendar grid
            Rectangle {
                width: parent.width - 141
                height: parent.height
                radius: 7
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#26282c" }
                    GradientStop { position: 1.0; color: "#0e0f11" }
                }
                border.color: ThemeValues.color("#00000060")
                border.width: 1

                Column {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 18

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "◀"
                            color: "#d1d5db"
                            font.pixelSize: 10
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -5
                                onClicked: {
                                    if (root.shownMonth === 0) {
                                        root.shownMonth = 11
                                        root.shownYear -= 1
                                    } else {
                                        root.shownMonth -= 1
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: Qt.formatDate(new Date(root.shownYear, root.shownMonth, 1), "MMMM yyyy")
                            color: "#a8e61d"
                            font.pixelSize: 12
                            font.bold: true
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "▶"
                            color: "#d1d5db"
                            font.pixelSize: 10
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -5
                                onClicked: {
                                    if (root.shownMonth === 11) {
                                        root.shownMonth = 0
                                        root.shownYear += 1
                                    } else {
                                        root.shownMonth += 1
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        Repeater {
                            model: ["S", "M", "T", "W", "T", "F", "S"]
                            Text {
                                required property string modelData
                                width: parent.width / 7
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: "#9ca3af"
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }

                    Grid {
                        columns: 7
                        width: parent.width
                        rowSpacing: 1

                        Repeater {
                            model: root.monthDays()
                            Item {
                                required property int modelData
                                readonly property bool isToday:
                                    modelData > 0
                                    && modelData === root.today.getDate()
                                    && root.shownMonth === root.today.getMonth()
                                    && root.shownYear === root.today.getFullYear()
                                width: parent.width / 7
                                height: 17

                                Rectangle {
                                    visible: isToday
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 15
                                    radius: 3
                                    color: "#a8e61d"
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData > 0 ? String(modelData) : ""
                                    color: isToday ? "#111111" : "#f3f4f6"
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
