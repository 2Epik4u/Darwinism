import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 210
    height: 190

    property var widgetConfig: ({ text: "", color: "#fef08a" })
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property bool flipped: false
    readonly property string noteColor: widgetConfig.color ?? "#fef08a"

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: root.flipped ? "#2c2c30" : root.noteColor
        border.color: ThemeValues.color("#00000030")
        border.width: 1

        // Top fold/grip bar
        Rectangle {
            width: parent.width
            height: 18
            color: ThemeValues.color("#00000014")
            visible: !root.flipped
        }

        Flickable {
            visible: !root.flipped
            anchors.fill: parent
            anchors.topMargin: 22
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.bottomMargin: 22
            contentHeight: noteEdit.contentHeight
            clip: true

            TextEdit {
                id: noteEdit
                width: parent.width
                text: widgetConfig.text ?? ""
                color: "#1c1c1e"
                font.pixelSize: 13
                wrapMode: TextEdit.Wrap
                onTextChanged: {
                    if (text !== (widgetConfig.text ?? "")) {
                        saveDebounce.restart()
                    }
                }
            }
        }

        Timer {
            id: saveDebounce
            interval: 400
            onTriggered: root.configChanged({ text: noteEdit.text, color: root.noteColor })
        }

        // Back: color picker
        Column {
            visible: root.flipped
            anchors.centerIn: parent
            spacing: 10

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Paper Color"
                color: "#ffffff"
                font.pixelSize: 12
                font.bold: true
            }

            Row {
                spacing: 8
                Repeater {
                    model: ["#fef08a", "#bfdbfe", "#bbf7d0", "#fbcfe8", "#ddd6fe"]
                    Rectangle {
                        required property string modelData
                        width: 26
                        height: 26
                        radius: 13
                        color: modelData
                        border.color: root.noteColor === modelData ? "#ffffff" : ThemeValues.color("#00000040")
                        border.width: root.noteColor === modelData ? 2 : 1
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.configChanged({ text: noteEdit.text, color: modelData })
                                root.flipped = false
                            }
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
            color: ThemeValues.color(infoMouse.containsMouse ? "#00000038" : "#00000018")
            Text {
                anchors.centerIn: parent
                text: "i"
                color: root.flipped ? "#ffffff" : "#1c1c1e"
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
