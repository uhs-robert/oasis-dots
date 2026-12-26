pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui.menu
import qs.ui.scroll
import "GalleryMoves.js" as Moves
import "../../ui/scroll/ScrollCue.js" as Cue

// Every style as a card, in Style.names order, which puts one family on each row of four. The section owns the cursor
// and the keys; this draws them and reports clicks.
Item {
    id: root

    property var st: Style
    property var names: []
    property int cursor: 0
    property bool focused: false
    property string active_name: ""
    signal picked(int index)

    // Cards are built one a frame once the popup has opened: all sixteen at once held the open for half a second.
    property int built: 0

    Timer {
        interval: root.built === 0 ? 250 : 16
        repeat: true
        running: root.built < root.names.length
        onTriggered: root.built++
    }

    readonly property real gap: Style.px(8)
    readonly property real pad: 5
    readonly property real name_height: Style.px(22)
    readonly property int columns: Moves.columns_for(root.width, 150, root.gap, 4)
    readonly property int row_count: Math.ceil(root.names.length / Math.max(1, root.columns))
    readonly property real card_width: Math.min(Style.px(270), Math.floor((root.width - (root.columns - 1) * root.gap) / root.columns))
    readonly property real chrome_height: root.pad * 2 + root.name_height
    // Shorter drawings so every row shows, down to the least that still reads; past that the grid scrolls.
    readonly property real screen_height: Math.min(Math.round((root.card_width - root.pad * 2) * 0.62), Math.max(96, Math.floor((root.height + root.gap) / Math.max(1, root.row_count) - root.gap - root.chrome_height)))

    readonly property int half_page_rows: Moves.half_page_rows(root.height, root.screen_height + root.chrome_height, root.gap)

    function reveal() {
        const card = cards.itemAt(root.cursor);
        if (!card || !root.focused) return;
        flick.contentY = Cue.reveal_target(card.y, card.height, flick.contentY, flick.height, flick.contentHeight, root.gap, cue.fade_height);
    }

    onCursorChanged: Qt.callLater(root.reveal)
    onFocusedChanged: Qt.callLater(root.reveal)
    onHeightChanged: Qt.callLater(root.reveal)

    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: grid.height
        boundsBehavior: Flickable.StopAtBounds

        Grid {
            id: grid
            anchors.horizontalCenter: parent.horizontalCenter
            columns: root.columns
            spacing: root.gap

            Repeater {
                id: cards
                model: root.names

                // The slot holds the grid's shape before its card is built.
                Loader {
                    id: slot
                    required property int index
                    required property string modelData
                    width: root.card_width
                    height: root.screen_height + root.chrome_height
                    active: slot.index < root.built

                    sourceComponent: Component {
                        MenuRow {
                            id: card
                            readonly property int index: slot.index
                            readonly property string modelData: slot.modelData
                            readonly property bool is_active: card.modelData === root.active_name

                            objectName: "style_card"
                            selected: root.focused && card.index === root.cursor
                            base_radius: 6

                            StyleCard {
                                x: root.pad
                                y: root.pad
                                width: card.width - root.pad * 2
                                height: root.screen_height
                                style_name: card.modelData
                            }

                            // The row's own hand is under the drawing, and it is all the mark a hand_cursor style has.
                            HandCursor {
                                visible: card.selected && root.st.hand_cursor
                                x: 3
                                anchors.verticalCenter: parent.verticalCenter
                                width: 19
                                height: 12
                            }

                            // On a narrow card the applied mark keeps its shape and drops the word.
                            readonly property bool cramped: card.is_active && name_text.implicitWidth + word_metrics.advanceWidth + root.pad * 2 + 20 > card.width

                            TextMetrics {
                                id: word_metrics
                                font: tag_text.font
                                text: tag_text.text
                            }

                            Text {
                                id: name_text
                                anchors.left: parent.left
                                anchors.leftMargin: root.pad + 1
                                anchors.right: tag.visible ? tag.left : parent.right
                                anchors.rightMargin: 4
                                anchors.bottom: parent.bottom
                                height: root.name_height + root.pad
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                text: (card.selected && root.st.row_cursor !== "" && !root.st.hand_cursor ? root.st.row_cursor + " " : "") + Style.label(card.modelData)
                                color: card.fg(card.is_active || card.selected ? root.st.text_strong : root.st.text_dim)
                                font.family: root.st.font_family
                                font.pixelSize: root.st.fs(-3)
                                font.bold: card.is_active
                            }

                            // The style's ON toggle form, so the applied style never shares a mark with the cursor.
                            Rectangle {
                                id: tag
                                readonly property string form: root.st.toggle_form
                                readonly property bool outlined: tag.form === "box" || tag.form === "pill"
                                readonly property color ink: card.fg(root.st.toggle_on)
                                visible: card.is_active
                                anchors.right: parent.right
                                anchors.rightMargin: root.pad + 1
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: (root.name_height + root.pad - tag.height) / 2
                                width: tag_row.implicitWidth + (tag.outlined ? 12 : 0)
                                height: tag_row.implicitHeight + (tag.outlined ? 4 : 0)
                                radius: tag.form === "pill" ? height / 2 : 0
                                color: tag.outlined ? Qt.alpha(tag.ink, tag.form === "pill" ? 0.28 : 0.14) : "transparent"
                                border.width: tag.outlined ? 1 : 0
                                border.color: tag.ink

                                Row {
                                    id: tag_row
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Rectangle {
                                        visible: tag.form === "glyph" || card.cramped
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.round(tag_text.font.pixelSize * 0.7)
                                        height: width
                                        color: tag.ink
                                    }

                                    Text {
                                        id: tag_text
                                        visible: !card.cramped
                                        text: tag.form === "brackets" ? "[ACTIVE]" : "ACTIVE"
                                        color: tag.ink
                                        font.family: root.st.font_family
                                        font.pixelSize: root.st.fs(-5)
                                        font.letterSpacing: 1
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.picked(card.index)
                            }
                        }
                    }
                }
            }
        }
    }

    ScrollCue {
        id: cue
        target: flick
        st: root.st
        gutter: root.gap
    }
}
