import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 224
    height: 204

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

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: ThemeValues.color(root.isSeaLion ? "#f5f5f7f2" : "#1c1c20d9")
        border.color: ThemeValues.color("#ffffff28")
        border.width: 1
        clip: true

        // Red header bar
        Rectangle {
            id: header
            width: parent.width
            height: 36
            color: "#d93829"

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "‹"
                color: "#ffffff"
                font.pixelSize: 18
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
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
                color: "#ffffff"
                font.pixelSize: 13
                font.bold: true
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "›"
                color: "#ffffff"
                font.pixelSize: 18
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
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

        Column {
            anchors.top: header.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10
            spacing: 4

            Row {
                width: parent.width
                Repeater {
                    model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
                    Text {
                        required property string modelData
                        width: (root.width - 20) / 7
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: root.isSeaLion ? "#6e6e73" : "#98989d"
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
                    model: root.monthDays()
                    Item {
                        required property int modelData
                        readonly property bool isToday:
                            modelData > 0
                            && modelData === root.today.getDate()
                            && root.shownMonth === root.today.getMonth()
                            && root.shownYear === root.today.getFullYear()
                        width: (root.width - 20) / 7
                        height: 22

                        Rectangle {
                            visible: isToday
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            radius: 10
                            color: "#d93829"
                        }
                        Text {
                            anchors.centerIn: parent
                            text: modelData > 0 ? String(modelData) : ""
                            color: isToday ? "#ffffff" : (root.isSeaLion ? "#1d1d1f" : "#f2f2f7")
                            font.pixelSize: 11
                            font.bold: isToday
                        }
                    }
                }
            }
        }
    }
}
