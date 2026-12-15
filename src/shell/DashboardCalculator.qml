import QtQuick
import "ThemeValues.js" as ThemeValues

Item {
    id: root
    width: 174
    height: 248

    property var widgetConfig: ({})
    property bool isSeaLion: false
    signal configChanged(var cfg)

    property string display: "0"
    property double stored: 0
    property string op: ""
    property bool clearNext: false
    property double memory: 0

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
        if (key === "c") {
            display = "0"
            stored = 0
            op = ""
            clearNext = false
            return
        }
        if (key === "mc") { memory = 0; return }
        if (key === "m+") { memory += parseFloat(display) || 0; clearNext = true; return }
        if (key === "m-") { memory -= parseFloat(display) || 0; clearNext = true; return }
        if (key === "mr") { display = String(Number(memory.toPrecision(10))); clearNext = true; return }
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

    // Classic orange Dashboard Calculator bezel
    Rectangle {
        anchors.fill: parent
        radius: 12
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#f28a24" }
            GradientStop { position: 1.0; color: "#d46208" }
        }
        border.color: ThemeValues.color("#ffffff55")
        border.width: 1

        // Inner brushed-silver metallic face
        Rectangle {
            anchors.fill: parent
            anchors.margins: 7
            radius: 7
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#e8eaed" }
                GradientStop { position: 1.0; color: "#cfd3d8" }
            }
            border.color: ThemeValues.color("#00000038")
            border.width: 1

            Column {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                // Classic sage-grey LCD window
                Rectangle {
                    width: parent.width
                    height: 34
                    radius: 5
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#aebaa0" }
                        GradientStop { position: 1.0; color: "#c8d3ba" }
                    }
                    border.color: ThemeValues.color("#00000050")
                    border.width: 1

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.display
                        color: "#1b2416"
                        font.pixelSize: 20
                        font.weight: Font.Medium
                        elide: Text.ElideLeft
                    }
                }

                // 4x5 classic pill buttons
                Grid {
                    columns: 4
                    columnSpacing: 6
                    rowSpacing: 6

                    Repeater {
                        model: [
                            "mc", "m+", "m-", "mr",
                            "7", "8", "9", "÷",
                            "4", "5", "6", "×",
                            "1", "2", "3", "−",
                            "0", ".", "c", "+"
                        ]

                        Rectangle {
                            required property string modelData
                            readonly property bool isMemory: ["mc", "m+", "m-", "mr"].includes(modelData)
                            readonly property bool isOp: ["÷", "×", "−", "+", "c"].includes(modelData)
                            width: 31
                            height: isMemory ? 20 : 28
                            radius: height / 2
                            gradient: Gradient {
                                GradientStop {
                                    position: 0.0
                                    color: keyMouse.pressed ? "#cfd4da" : (isMemory ? "#d7dce2" : "#ffffff")
                                }
                                GradientStop {
                                    position: 1.0
                                    color: keyMouse.pressed ? "#b5bcc4" : (isMemory ? "#bcc2ca" : "#e1e5ea")
                                }
                            }
                            border.color: ThemeValues.color("#00000038")
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: "#2c2f33"
                                font.pixelSize: isMemory ? 10 : 14
                                font.weight: isOp || isMemory ? Font.Medium : Font.Normal
                            }

                            MouseArea {
                                id: keyMouse
                                anchors.fill: parent
                                onClicked: root.press(modelData)
                            }
                        }
                    }
                }

                // Bottom wide '=' bar (or classic tall '=' — clean full-width pill)
                Rectangle {
                    width: parent.width
                    height: 22
                    radius: 11
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: eqMouse.pressed ? "#d4d8de" : "#ffffff" }
                        GradientStop { position: 1.0; color: eqMouse.pressed ? "#b8bec6" : "#dfe3e8" }
                    }
                    border.color: ThemeValues.color("#00000038")
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "="
                        color: "#2c2f33"
                        font.pixelSize: 15
                        font.bold: true
                    }
                    MouseArea {
                        id: eqMouse
                        anchors.fill: parent
                        onClicked: root.press("=")
                    }
                }
            }
        }
    }
}
