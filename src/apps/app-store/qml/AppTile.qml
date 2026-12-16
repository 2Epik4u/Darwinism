// One app in the Featured grid: its icon, name and category, and the small
// button that gets it. Pressing the icon or the name opens the app's page.

import QtQuick

Item {
    id: tile

    required property var looks
    required property var app

    signal chosen()

    width: looks.value("tile_width")
    height: looks.value("tile_height")

    AppIcon {
        id: icon
        width: tile.looks.value("tile_icon_size")
        height: width
        app: tile.app

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.chosen()
        }
    }

    Column {
        anchors.left: icon.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 8
        spacing: 2

        StoreText {
            width: parent.width
            looks: tile.looks
            kind: "name"
            text: tile.app.title

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tile.chosen()
            }
        }

        StoreText {
            width: parent.width
            looks: tile.looks
            kind: "small"
            color: tile.looks.color("secondary_text_color")
            text: {
                const cat = tile.app.category || (tile.app.kind === "extension" ? tile.looks.word("extension_category") : "")
                const src = tile.app.source_label ?? ""
                return cat && src ? `${cat} · ${src}` : (cat || src)
            }
        }

        Row {
            visible: (tile.app.rating ?? 0) > 0 && tile.looks.picture("star_filled") !== ""
            spacing: 2
            Repeater {
                model: 5
                Image {
                    required property int index
                    width: 10
                    height: 10
                    source: tile.looks.picture((tile.app.rating ?? 0) >= index + 0.5 ? "star_filled" : "star_hollow")
                }
            }
        }

        // The gap above the button.
        Item { width: 1; height: (tile.app.rating ?? 0) > 0 && tile.looks.picture("star_filled") !== "" ? 2 : 10 }

        StoreButton {
            looks: tile.looks
            app: tile.app
            small: true
        }
    }
}
