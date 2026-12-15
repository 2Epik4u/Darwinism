import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 184
    height: 236

    property var widgetConfig: ({})
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property string display: "0"
    property double stored: 0
    property string op: ""
    property bool clearNext: false

    function press(key) {
        if (key >= "0" && key <= "9") {
            if (clearNext || display === "0") {
                display = key
                clearNext = false
            } else if (display.length < 11) {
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
        if (key === "±") {
            const v = parseFloat(display)
            if (!isNaN(v) && v !== 0) {
                display = String(-v)
            }
            return
        }
        if (key === "%") {
            const v = parseFloat(display)
            if (!isNaN(v)) {
                display = String(v / 100)
            }
            return
        }
        if (key === "=") {
            compute()
            op = ""
            clearNext = true
            return
        }
        if (op !== "" && !clearNext) {
            compute()
        } else {
            stored = parseFloat(display)
        }
        op = key
        clearNext = true
    }

    function compute() {
        const cur = parseFloat(display)
        if (isNaN(cur)) {
            return
        }
        let res = cur
        if (op === "+") res = stored + cur
        else if (op === "−") res = stored - cur
        else if (op === "×") res = stored * cur
        else if (op === "÷") res = cur === 0 ? NaN : stored / cur
        stored = res
        display = isNaN(res) ? "Error" : String(Number(res.toPrecision(10)))
    }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: ThemeValues.color(root.isSeaLion ? "#2a2c30f2" : "#1c1c20d9")
        border.color: ThemeValues.color("#ffffff28")
        border.width: 1

        Column {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // LCD display
            Rectangle {
                width: parent.width
                height: 44
                radius: 7
                color: root.isSeaLion ? "#c7d3b4" : "#111114"
                border.color: ThemeValues.color("#00000040")
                border.width: 1

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.display
                    color: root.isSeaLion ? "#1c2118" : "#ffffff"
                    font.pixelSize: 22
                    font.weight: Font.Light
                    elide: Text.ElideLeft
                }
            }

            Column {
                spacing: 6

                Repeater {
                    model: [
                        ["C", "±", "%", "÷"],
                        ["7", "8", "9", "×"],
                        ["4", "5", "6", "−"],
                        ["1", "2", "3", "+"],
                        ["0", ".", "="]
                    ]

                    Row {
                        required property var modelData
                        spacing: 6

                        Repeater {
                            model: modelData

                            Rectangle {
                                required property string modelData
                                readonly property bool isOp: ["÷", "×", "−", "+", "="].includes(modelData)
                                readonly property bool isWide: modelData === "0"
                                width: isWide ? 78 : 36
                                height: 30
                                radius: 6
                                color: btnMouse.pressed
                                    ? (isOp ? "#cc7a00" : ThemeValues.color("#ffffff55"))
                                    : (isOp ? "#ff9f0a" : ThemeValues.color("#ffffff24"))

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: "#ffffff"
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                }
                                MouseArea {
                                    id: btnMouse
                                    anchors.fill: parent
                                    onClicked: root.press(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
