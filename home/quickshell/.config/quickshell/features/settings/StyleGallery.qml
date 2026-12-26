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

    // A card's drawing is built only once the cards are wanted, one a frame: all sixteen held Settings' open for half a
    // second. Until then its slot holds the name and the applied mark at the card's final size.
    property bool wanted: false
    property int built: 0
    // False for the turn the gallery is made in, so that a Settings request entering the pane on the Style row, as
    // the popup opens, does not count as the cursor moving there.
    property bool settled: false

    Component.onCompleted: Qt.callLater(() => root.settled = true)

    Timer {
        interval: 16
        repeat: true
        running: root.wanted && root.built < root.names.length
        onTriggered: root.built++
    }

    // A popup opening under a resting pointer hovers it without moving it.
    HoverHandler {
        id: hover
        property var rest: null
        enabled: !root.wanted
        onHoveredChanged: if (!hover.hovered) hover.rest = null
        onPointChanged: {
            if (!hover.hovered) return;
            const at = hover.point.scenePosition;
            if (hover.rest === null) hover.rest = Qt.point(at.x, at.y);
            else if (Math.abs(at.x - hover.rest.x) + Math.abs(at.y - hover.rest.y) > 1) root.wanted = true;
        }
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

                // A slot is a handful of items, so that sixteen of them cost the open little. The card's row and
                // drawing are loaded into it.
                Item {
                    id: slot
                    required property int index
                    required property string modelData
                    readonly property bool is_active: slot.modelData === root.active_name
                    readonly property bool selected: root.focused && slot.index === root.cursor
                    // MenuRow's inverse text colour, once the selected slot has its row.
                    function fg(c) {
                        return card.item ? card.item.fg(c) : c;
                    }

                    objectName: "style_card"
                    width: root.card_width
                    height: root.screen_height + root.chrome_height

                    Loader {
                        id: card
                        anchors.fill: parent
                        active: slot.index < root.built || slot.selected
                        sourceComponent: MenuRow {
                            selected: slot.selected
                            base_radius: 6
                        }
                    }

                    Loader {
                        id: drawing
                        x: root.pad
                        y: root.pad
                        width: slot.width - root.pad * 2
                        height: root.screen_height
                        active: slot.index < root.built

                        sourceComponent: StyleCard {
                            style_name: slot.modelData
                        }
                    }

                    Rectangle {
                        visible: !drawing.active
                        anchors.fill: drawing
                        color: "transparent"
                        border.width: 1
                        border.color: slot.fg(Qt.alpha(root.st.text_muted, 0.45))
                        radius: Style.radius(4)
                    }

                    // The row's own hand is under the drawing, and it is all the mark a hand_cursor style has.
                    Loader {
                        x: 3
                        anchors.verticalCenter: parent.verticalCenter
                        active: slot.selected && root.st.hand_cursor
                        sourceComponent: HandCursor {
                            width: 19
                            height: 12
                        }
                    }

                    Text {
                        id: name_text
                        anchors.left: parent.left
                        anchors.leftMargin: root.pad + 1
                        anchors.right: tag.active ? tag.left : parent.right
                        anchors.rightMargin: 4
                        anchors.bottom: parent.bottom
                        height: root.name_height + root.pad
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: (slot.selected && root.st.row_cursor !== "" && !root.st.hand_cursor ? root.st.row_cursor + " " : "") + Style.label(slot.modelData)
                        color: slot.fg(slot.is_active || slot.selected ? root.st.text_strong : root.st.text_dim)
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                        font.bold: slot.is_active
                    }

                    // The style's ON toggle form, so the applied style never shares a mark with the cursor.
                    Loader {
                        id: tag
                        active: slot.is_active
                        anchors.right: parent.right
                        anchors.rightMargin: root.pad + 1
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: tag.item ? (root.name_height + root.pad - tag.item.height) / 2 : 0

                        sourceComponent: Rectangle {
                            id: mark
                            readonly property string form: root.st.toggle_form
                            readonly property bool outlined: mark.form === "box" || mark.form === "pill"
                            readonly property color ink: slot.fg(root.st.toggle_on)
                            // On a narrow card the mark keeps its shape and drops the word.
                            readonly property bool cramped: name_text.implicitWidth + word_metrics.advanceWidth + root.pad * 2 + 20 > slot.width

                            implicitWidth: tag_row.implicitWidth + (mark.outlined ? 12 : 0)
                            implicitHeight: tag_row.implicitHeight + (mark.outlined ? 4 : 0)
                            radius: mark.form === "pill" ? height / 2 : 0
                            color: mark.outlined ? Qt.alpha(mark.ink, mark.form === "pill" ? 0.28 : 0.14) : "transparent"
                            border.width: mark.outlined ? 1 : 0
                            border.color: mark.ink

                            TextMetrics {
                                id: word_metrics
                                font: tag_text.font
                                text: tag_text.text
                            }

                            Row {
                                id: tag_row
                                anchors.centerIn: parent
                                spacing: 4

                                Rectangle {
                                    visible: mark.form === "glyph" || mark.cramped
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.round(tag_text.font.pixelSize * 0.7)
                                    height: width
                                    color: mark.ink
                                }

                                Text {
                                    id: tag_text
                                    visible: !mark.cramped
                                    text: mark.form === "brackets" ? "[ACTIVE]" : "ACTIVE"
                                    color: mark.ink
                                    font.family: root.st.font_family
                                    font.pixelSize: root.st.fs(-5)
                                    font.letterSpacing: 1
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.picked(slot.index)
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
