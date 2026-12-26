import QtQuick
import qs.ui.effects
import qs.ui.menu
import qs.ui.scroll
import qs.theme
import qs.features.audio
import qs.styles.nes.widgets as Nes
import "PackageNote.js" as PackageNote
import "../../ui/scroll/ScrollCue.js" as Cue

// A Zelda inventory: one item tile per package, the selected one boxed and described in a window right under them.
Item {
    id: root

    required property var popup
    readonly property var st: Style.for_item(root)
    readonly property var list: root.popup.current_list
    readonly property var chosen: root.list[root.popup.selected] || null
    readonly property int columns: Math.max(1, Math.floor(root.width / Style.px(52)))
    // Past this many rows the grid scrolls, so a long list never outgrows the screen.
    readonly property int max_rows: 5
    readonly property int window_gap: 14

    implicitHeight: grid.height + root.window_gap + description.height

    // Sword, potion, key, rupee, bomb, shield: rows of palette indices with a palette each.
    readonly property var icons: [
        [".......2", "......20", ".....20.", "..1.20..", "...10...", "...11...", "..1..1..", ".1......"],
        ["...11...", "...22...", "..1..1..", ".100001.", ".100001.", ".100001.", "..1111..", "........"],
        [".111....", "1...1...", "1...1...", ".1111111", "....1.1.", "....1.1.", "........", "........"],
        ["...11...", "..1221..", ".120021.", ".100001.", ".100001.", ".100001.", "..1001..", "...11..."],
        [".....2..", "....1...", "..1111..", ".100001.", ".102001.", ".100001.", "..1111..", "........"],
        [".111111.", ".100001.", ".102201.", ".102201.", ".100001.", "..1001..", "...11...", "........"]
    ]
    readonly property var palettes: [
        [Theme.theme_primary_light, Theme.bright_yellow, Theme.fg_strong],
        [Theme.red, Theme.fg_dim, Theme.fg_strong],
        [Theme.yellow, Theme.yellow, Theme.yellow],
        [Theme.green, Qt.darker(Theme.green, 1.6), Theme.fg_strong],
        [Theme.blue, Theme.theme_primary_strong, Theme.bright_yellow],
        [Theme.theme_primary, Theme.bright_yellow, Theme.red]
    ]

    function icon_of(name) {
        let h = 0;
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 9973;
        return h % root.icons.length;
    }

    function reveal_selected() {
        grid.positionViewAtIndex(root.popup.selected, GridView.Contain);
        // Contain alone leaves the tile under the cue's fade.
        const tile = grid.itemAtIndex(root.popup.selected);
        if (tile) grid.contentY = Cue.reveal_target(tile.y, tile.height, grid.contentY, grid.height, grid.contentHeight, 0, cue.fade_height);
    }

    Connections {
        target: root.popup
        function onSelectedChanged() {
            root.reveal_selected();
        }
    }

    GridView {
        id: grid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        // A longer list adds a slice of the next row, so the cue fades that and not the names in the last full row.
        readonly property int rows: Math.ceil(root.list.length / root.columns)
        height: rows > root.max_rows ? root.max_rows * cellHeight + cue.fade_height : rows * cellHeight
        clip: true
        cellWidth: Math.floor(root.width / root.columns)
        cellHeight: Style.px(52)
        model: root.list
        currentIndex: root.popup.selected
        boundsBehavior: Flickable.StopAtBounds
        // A refresh replaces the model, which scrolls back to the top while the selection stays further down.
        onModelChanged: Qt.callLater(root.reveal_selected)

        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool selected: tile.index === root.popup.selected
            readonly property int icon: root.icon_of(tile.modelData.name)

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                visible: tile.selected
                anchors.fill: parent
                anchors.margins: 2
                color: "transparent"
                border.width: 2
                border.color: root.st.caret_color
            }

            PixelSprite {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 7
                pixel: 3
                rows: root.icons[tile.icon]
                colors: root.palettes[tile.icon].concat(["transparent"])
            }

            RowLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                width: parent.width - 8
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                label: tile.modelData.name
                color: tile.selected ? root.st.text_strong : root.st.text_muted
                font.family: root.st.font_family
                font.pixelSize: 8
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.popup.selected = tile.index;
                    ThemeAudio.play("cursor");
                }
            }
        }
    }

    ScrollCue {
        id: cue
        target: grid
        st: root.st
    }

    // Its height holds the longest description, so moving the selection never resizes the popup.
    Nes.DqWindow {
        id: description
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 2
        anchors.top: grid.bottom
        anchors.topMargin: root.window_gap
        // 18 (sides and bottom) and 20 (top, under the title) clear the DqWindow double border and pad inside it.
        height: Math.max(held.height, words.height) + 38
        title: root.chosen ? "ITEM " + (root.popup.selected + 1) + "/" + root.list.length : ""

        Rectangle {
            id: held
            x: 18
            y: 20
            width: 52
            height: 52
            color: "transparent"
            border.width: 2
            border.color: root.st.caret_color

            PixelSprite {
                readonly property int icon: root.chosen ? root.icon_of(root.chosen.name) : 0
                anchors.centerIn: parent
                pixel: 5
                rows: root.icons[icon]
                colors: root.palettes[icon].concat(["transparent"])
            }
        }

        Item {
            id: words
            anchors.left: held.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: held.y
            height: name_room + versions_room + note_room.height + 16

            // Two lines each, at the font's size plus the leading Press Start 2P lacks.
            readonly property int name_line: root.st.fs(0) + 4
            readonly property int name_room: name_line * 2
            readonly property int versions_room: root.st.fs(-4) * 2 + 5

            Column {
                width: parent.width

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    lineHeightMode: Text.FixedHeight
                    lineHeight: words.name_line
                    textFormat: Text.PlainText
                    text: root.chosen ? root.chosen.name : ""
                    color: root.st.text_strong
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(0)
                }

                Item {
                    width: 1
                    height: 7
                }

                // The new version drops to its own line when both do not fit on one.
                Flow {
                    id: versions
                    width: parent.width
                    spacing: 5

                    Text {
                        width: Math.min(implicitWidth, versions.width)
                        rightPadding: 5
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        text: root.chosen ? root.chosen.old : ""
                        color: root.st.text_muted
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }

                    Text {
                        width: Math.min(implicitWidth, versions.width)
                        elide: Text.ElideMiddle
                        textFormat: Text.StyledText
                        text: root.chosen ? "\u25b6 <font color=\"" + Theme.yellow + "\">" + root.chosen.new + "</font>" : ""
                        color: root.st.text_muted
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-4)
                    }
                }

                Item {
                    width: 1
                    height: 9
                }

                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    lineHeight: 1.4
                    text: root.chosen ? PackageNote.note(root.chosen.name, root.popup.current_sub === 1) : ""
                    color: root.st.text_dim
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-4)
                }
            }

            // Holds the note's room at the longest note, which wraps on a narrow popup.
            Text {
                id: note_room
                visible: false
                width: parent.width
                wrapMode: Text.Wrap
                lineHeight: 1.4
                text: PackageNote.note("linux", false)
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(-4)
            }
        }
    }
}
