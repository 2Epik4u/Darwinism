// The Featured, Category, and Search pages:
// - Featured shows a source filter bar, curated Featured picks, and App Store
//   category rows with "See All ›" links.
// - Category and Search views use a virtualized GridView so thousands of
//   distro/Flatpak/AUR packages scroll smoothly.

import QtQuick
import "../../../shell" as Shell

Item {
    id: page

    required property var looks
    required property var apps
    required property string heading
    required property string extensionsHeading
    property bool isFlatList: false

    signal appChosen(string name)
    signal categoryChosen(string category)

    property string sourceFilter: "All"

    readonly property var availableSources: {
        const set = {}
        const list = ["All"]
        for (const app of apps) {
            const label = app.source_label || "Darwinism"
            if (!set[label]) {
                set[label] = true
                list.push(label)
            }
        }
        return list
    }

    readonly property var filteredApps: sourceFilter === "All"
        ? apps
        : apps.filter(app => (app.source_label || "Darwinism") === sourceFilter)

    readonly property var programs: filteredApps.filter(app => app.kind !== "extension")
    readonly property var extensions: filteredApps.filter(app => app.kind === "extension")

    readonly property var featuredPicks: {
        const darwinism = programs.filter(a => (a.source || "darwinism") === "darwinism")
        const withShots = programs.filter(a => (a.source || "darwinism") !== "darwinism"
            && (a.screenshots?.length ?? 0) > 0 && (a.icon ?? "") !== "")
        const rest = programs.filter(a => (a.source || "darwinism") !== "darwinism"
            && !((a.screenshots?.length ?? 0) > 0 && (a.icon ?? "") !== ""))
        return darwinism.concat(withShots.slice(0, 12)).concat(rest.slice(0, Math.max(0, 12 - darwinism.length - withShots.length))).slice(0, 15)
    }

    readonly property var categoryOrder: [
        "Developer Tools",
        "Graphics & Design",
        "Productivity",
        "Video & Audio",
        "Internet",
        "Games",
        "Education",
        "Utilities",
    ]

    readonly property var categorySections: {
        if (isFlatList) {
            return []
        }
        const buckets = {}
        for (const cat of categoryOrder) {
            buckets[cat] = []
        }
        for (const app of programs) {
            const cat = app.category || "Utilities"
            if (!buckets[cat]) {
                buckets[cat] = []
            }
            buckets[cat].push(app)
        }
        const out = []
        for (const cat of Object.keys(buckets)) {
            if (buckets[cat].length > 0) {
                out.push({ name: cat, total: buckets[cat].length, items: buckets[cat].slice(0, 6) })
            }
        }
        return out
    }

    readonly property real margin: looks.value("side_margin")

    // Source filter bar (when more than 1 source exists).
    Row {
        id: filterBar
        visible: page.availableSources.length > 2
        x: page.margin
        y: page.margin
        height: visible ? 26 : 0
        spacing: 6

        Repeater {
            model: page.availableSources

            Item {
                required property string modelData
                readonly property bool active: page.sourceFilter === modelData
                width: filterLabel.implicitWidth + 18
                height: 24

                Shell.Fill {
                    anchors.fill: parent
                    themeDirectory: page.looks.themeDirectory
                    fill: parent.active
                        ? page.looks.value("button_confirm")
                        : page.looks.value("button")
                }

                StoreText {
                    id: filterLabel
                    anchors.centerIn: parent
                    looks: page.looks
                    kind: "small"
                    color: parent.active
                        ? page.looks.color("button_confirm_text_color")
                        : page.looks.color("button_text_color")
                    text: modelData
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.sourceFilter = modelData
                }
            }
        }
    }

    // Virtualized GridView for Category & Search results (handles thousands of apps).
    GridView {
        id: flatGrid
        visible: page.isFlatList
        anchors {
            top: filterBar.bottom
            topMargin: filterBar.visible ? 12 : page.margin
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: page.margin
            rightMargin: page.margin
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cellWidth: page.looks.value("tile_width") + 8
        cellHeight: page.looks.value("tile_height") + 8

        header: SectionHeading {
            width: flatGrid.width
            looks: page.looks
            text: page.heading
        }

        model: page.isFlatList ? page.filteredApps : []

        delegate: Item {
            required property var modelData
            width: flatGrid.cellWidth
            height: flatGrid.cellHeight

            AppTile {
                looks: page.looks
                app: modelData
                onChosen: page.appChosen(modelData.name)
            }
        }
    }

    // Curated Featured + Category Sections view.
    Flickable {
        id: featuredFlick
        visible: !page.isFlatList
        anchors {
            top: filterBar.bottom
            topMargin: filterBar.visible ? 12 : page.margin
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentHeight: content.height + page.margin
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TrackpadScroll {}

        component TileGrid: Flow {
            required property var tiles
            width: parent.width
            spacing: 8

            Repeater {
                model: parent.tiles

                AppTile {
                    required property var modelData
                    looks: page.looks
                    app: modelData
                    onChosen: page.appChosen(modelData.name)
                }
            }
        }

        Column {
            id: content
            x: page.margin
            width: page.width - 2 * x
            spacing: 18

            SectionHeading {
                width: parent.width
                looks: page.looks
                text: page.heading
            }

            TileGrid {
                visible: page.featuredPicks.length > 0
                tiles: page.featuredPicks
            }

            Repeater {
                model: page.categorySections

                Column {
                    required property var modelData
                    width: content.width
                    spacing: 12

                    SectionHeading {
                        width: parent.width
                        looks: page.looks
                        text: modelData.name

                        StoreText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: modelData.total > 6
                            looks: page.looks
                            kind: "small"
                            color: page.looks.color("secondary_text_color")
                            text: "See All (" + modelData.total + ") ›"
                            font.underline: seeAllArea.containsMouse

                            MouseArea {
                                id: seeAllArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.categoryChosen(modelData.name)
                            }
                        }
                    }

                    TileGrid {
                        tiles: modelData.items
                    }
                }
            }

            SectionHeading {
                visible: page.extensions.length > 0
                width: parent.width
                looks: page.looks
                text: page.extensionsHeading
            }

            TileGrid {
                visible: page.extensions.length > 0
                tiles: page.extensions
            }
        }
    }
}
