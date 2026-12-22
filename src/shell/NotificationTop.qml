import QtQuick

Item {
    id: slot

    property var list: null
    property var extension: null
    property bool open: false

    readonly property var looks: extension?.looks ?? ({})
    readonly property var chosen: extension?.settings ?? ({})
    readonly property var words: extension?.manifest?.words ?? ({})
    readonly property string images: extension?.classicImagesDir ? "file://" + extension.classicImagesDir + "/" : ""
    readonly property var banners: list?.banners ?? null
    function picture(name) {
        return images !== "" ? images + name : ""
    }

    implicitHeight: (looks.switch_row_height ?? 50) + (looks.button_row_height ?? 42)

    property var background: null
    readonly property var current: background?.launchChoice ?? null

    function iconFor(choice) {
        return background && choice ? background.iconFor(choice) : ""
    }
    function labelFor(choice) {
        return background && choice ? background.labelFor(choice) : ""
    }
    function launch() {
        if (background && background.launch() && list) {
            list.open = false
        }
    }

    Item {
        id: switchRow
        width: parent.width
        height: slot.looks.switch_row_height ?? 50

        Text {
            x: slot.looks.switch_row_text_left ?? 34
            anchors.verticalCenter: toggle.verticalCenter
            text: slot.words.show_alerts ?? "Show Alerts and Banners"
            color: slot.looks.switch_row_text_color ?? "#ffffff"
            style: Text.Raised
            styleColor: slot.looks.switch_row_text_shadow ?? "#00000099"
            font.family: slot.looks.font_family ?? slot.list?.settings?.theme?.fonts?.interface?.family ?? "Lucida Grande"
            font.pixelSize: 13
            font.bold: true
        }

        Item {
            id: toggle
            readonly property bool on: !(slot.banners?.paused ?? false)
            width: slot.looks.switch_width ?? 64
            height: slot.looks.switch_height ?? 21
            x: parent.width - width - (slot.looks.switch_right ?? 11)
            y: slot.looks.switch_top ?? 15

            Image {
                source: slot.picture("switch-off.png")
            }
            Image {
                source: slot.picture("switch-on.png")
                opacity: toggle.on ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
            Image {
                x: toggle.on ? toggle.width - width + 2 : -2
                source: slot.picture((knobArea.pressed ? "switch_knobPressed.png" : "switch_knob.png"))
                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
            }
            MouseArea {
                id: knobArea
                anchors.fill: parent
                onClicked: {
                    if (slot.banners) {
                        slot.banners.paused = !slot.banners.paused
                    }
                }
            }
        }
    }

    Item {
        id: buttonRow
        y: switchRow.height
        width: parent.width
        height: slot.looks.button_row_height ?? 42

        Item {
            id: button
            x: slot.looks.button_side ?? 25
            y: slot.looks.button_top ?? 9
            width: parent.width - 2 * x
            height: slot.looks.button_height ?? 24
            readonly property string state_: buttonArea.pressed && buttonArea.pressedButtons & Qt.LeftButton
                                             ? "pressed" : "normal"

            Image {
                id: leftCap
                source: slot.picture("share_" + button.state_ + "LeftCap.png")
                height: parent.height
            }
            Image {
                x: leftCap.width
                width: parent.width - leftCap.width - rightCap.width
                height: parent.height
                source: slot.picture("share_" + button.state_ + "Tile.png")
                fillMode: Image.Stretch
            }
            Image {
                id: rightCap
                x: parent.width - width
                height: parent.height
                source: slot.picture("share_" + button.state_ + "RightCap.png")
            }

            Row {
                anchors.centerIn: parent
                spacing: slot.looks.button_icon_gap ?? 5
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: slot.looks.button_icon_size ?? 16
                    height: width
                    sourceSize: Qt.size(width * 2, height * 2)
                    source: slot.iconFor(slot.current)
                    visible: source !== ""
                    opacity: button.state_ === "pressed" ? 1 : 0.85
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: slot.labelFor(slot.current)
                    color: button.state_ === "pressed"
                        ? (slot.looks.button_text_pressed_color ?? "#ffffff")
                        : (slot.looks.button_text_color ?? "#b4b6bb")
                    style: Text.Raised
                    styleColor: slot.looks.button_text_shadow ?? "#00000080"
                    font.family: slot.looks.font_family ?? slot.list?.settings?.theme?.fonts?.interface?.family ?? "Lucida Grande"
                    font.pixelSize: slot.looks.font_size ?? 12
                    font.bold: true
                }
            }

            MouseArea {
                id: buttonArea
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        if (slot.background) {
                            slot.background.choose()
                        }
                    } else {
                        slot.launch()
                    }
                }
            }
        }
    }
}
