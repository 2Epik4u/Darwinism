// The search field at the toolbar's right: the theme's rounded field with
// its magnifier (search_icon) at the left. Escape empties it.

import QtQuick
import "../../../shell" as Shell

Item {
    id: field

    required property var looks
    property alias text: input.text

    width: looks.value("search_field_size")[0]
    height: looks.value("search_field_size")[1]

    Shell.Fill {
        anchors.fill: parent
        themeDirectory: field.looks.themeDirectory
        fill: field.looks.value("search_field")
    }

    Image {
        id: icon
        x: Math.round((field.height - width) / 2) + 2
        anchors.verticalCenter: parent.verticalCenter
        source: field.looks.picture("search_icon")
        visible: source != ""
    }

    // Vector magnifier fallback when the theme has no search_icon picture (Mojave).
    Item {
        id: vecIcon
        visible: !icon.visible
        x: 8
        width: 12
        height: 12
        anchors.verticalCenter: parent.verticalCenter
        opacity: 0.65

        Rectangle {
            x: 0.5
            y: 0.5
            width: 8
            height: 8
            radius: width / 2
            color: "transparent"
            border.width: 1.4
            border.color: field.looks.color("search_text_color")
        }
        Rectangle {
            x: 7.4
            y: 8.2
            width: 4
            height: 1.4
            radius: 0.7
            rotation: 45
            transformOrigin: Item.Left
            color: field.looks.color("search_text_color")
        }
    }

    TextInput {
        id: input
        anchors.left: icon.visible ? icon.right : vecIcon.right
        anchors.leftMargin: 5
        anchors.right: parent.right
        anchors.rightMargin: field.height / 2
        anchors.verticalCenter: parent.verticalCenter
        readonly property var themeFont: field.looks.font("text")
        font.family: themeFont.family
        font.pixelSize: themeFont.size
        color: field.looks.color("search_text_color")
        selectByMouse: true
        clip: true
        Keys.onEscapePressed: text = ""

        StoreText {
            anchors.fill: parent
            visible: input.text === "" && !input.activeFocus
            looks: field.looks
            color: field.looks.color("secondary_text_color")
            text: field.looks.word("search")
            verticalAlignment: Text.AlignVCenter
        }
    }
}
