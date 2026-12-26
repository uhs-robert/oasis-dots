pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.ui
import qs.ui.menu
import "GalleryMoves.js" as Moves

// The picture of the style at `cursor`, large, over a strip of every style in Style.names order. The section owns the
// cursor and the keys; this draws them and reports the mouse.
Item {
    id: root

    property var st: Style
    property var names: []
    property int cursor: 0
    property bool focused: false
    property string active_name: ""
    signal picked(int index)
    signal stepped(int delta)

    readonly property real gap: Style.px(8)
    readonly property real pad: 5
    readonly property real name_height: Style.px(22)
    readonly property real thumb_width: Style.px(128)
    // The shown picture's shape, kept while the next one loads. 16:9 stands in until the first has.
    property real picture_aspect: 16 / 9
    readonly property real thumb_height: Math.round(root.thumb_width / root.picture_aspect)
    readonly property real cell_width: root.thumb_width + root.pad * 2 + 4
    readonly property int half_page_cells: Moves.half_page_cells(root.width, root.cell_width)
    readonly property var shown: root.picture_of(root.cursor)

    function picture_of(index) {
        // `count` makes a binding on this run again once the objects exist.
        return index >= 0 && index < pictures.count ? pictures.objectAt(index) : null;
    }

    Instantiator {
        id: pictures
        model: root.names

        delegate: StylePicture {
            required property string modelData
            style_name: modelData
        }
    }

    Item {
        id: hero
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(0, root.height - strip.height - root.gap)

        readonly property bool has_picture: !!root.shown && !root.shown.missing
        // Its own size at most (never upscaled), and no more than the room, inside the 1px border.
        readonly property real fit: Math.max(0, Math.min(1, (hero.width - 2) / big.implicitWidth, (hero.height - 2) / big.implicitHeight))
        readonly property real stand_in_width: Math.max(0, Math.min(hero.width, hero.height * root.picture_aspect))

        Rectangle {
            id: picture_frame
            objectName: "style_picture"
            anchors.horizontalCenter: parent.horizontalCenter
            width: !hero.has_picture ? hero.stand_in_width : big.implicitWidth > 0 ? Math.round(big.implicitWidth * hero.fit) + 2 : 0
            height: !hero.has_picture ? Math.round(hero.stand_in_width / root.picture_aspect) : big.implicitHeight > 0 ? Math.round(big.implicitHeight * hero.fit) + 2 : 0
            radius: Style.px(4)
            color: hero.has_picture ? "transparent" : Theme.bg_shadow
            border.width: 1
            border.color: root.focused ? root.st.text_accent : Qt.alpha(root.st.text_muted, 0.4)

            Image {
                id: big
                anchors.fill: parent
                anchors.margins: 1
                source: root.shown ? root.shown.url : ""
                // Scaled while decoding, which keeps small text sharper than scaling on screen. Sized by the whole
                // gallery, not the room left over the strip, whose height follows this picture's shape.
                sourceSize: Qt.size(Math.round(root.width * Screen.devicePixelRatio) - 2, Math.round(root.height * Screen.devicePixelRatio) - 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                retainWhileLoading: true
                // A cached copy would outlive a re-shot file.
                cache: false
                onStatusChanged: if (big.status === Image.Ready && big.implicitHeight > 0) root.picture_aspect = big.implicitWidth / big.implicitHeight
            }

            Column {
                visible: !hero.has_picture
                anchors.centerIn: parent
                width: parent.width - root.gap * 4
                spacing: root.gap

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.names.length ? Style.label(root.names[root.cursor]) : ""
                    color: root.st.text_strong
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(2)
                }

                Text {
                    readonly property var style: Style.styles[root.names[root.cursor]]
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: style ? style.blurb : ""
                    color: root.st.text_dim
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-2)
                }
            }
        }
    }

    Filmstrip {
        id: strip
        anchors.left: parent.left
        anchors.right: parent.right
        y: Math.min(picture_frame.height + root.gap, root.height - strip.height)
        height: root.thumb_height + root.pad * 2 + root.name_height
        cursor: root.cursor
        cell_width: root.cell_width
        model: root.names

        delegate: Item {
            id: cell
            required property int index
            required property string modelData
            readonly property var picture: root.picture_of(cell.index)
            readonly property bool is_active: cell.modelData === root.active_name
            readonly property bool here: cell.index === root.cursor
            readonly property bool selected: root.focused && cell.here
            // MenuRow's inverse text colour on the selected cell.
            function fg(c) {
                return card.fg(c);
            }

            objectName: "style_cell"
            width: root.cell_width
            height: strip.height

            Item {
                anchors.fill: parent
                anchors.leftMargin: 2
                anchors.rightMargin: 2

                MenuRow {
                    id: card
                    anchors.fill: parent
                    selected: cell.selected
                    base_radius: 6
                }

                Rectangle {
                    x: root.pad
                    y: root.pad
                    width: root.thumb_width
                    height: root.thumb_height
                    radius: Style.radius(4)
                    color: Theme.bg_shadow
                    border.width: cell.here ? 2 : 1
                    border.color: cell.fg(cell.here ? (root.focused ? root.st.text_accent : root.st.text_muted) : Qt.alpha(root.st.text_muted, 0.3))

                    Image {
                        id: thumb
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        source: cell.picture ? cell.picture.url : ""
                        sourceSize.width: Math.round(root.thumb_width * Screen.devicePixelRatio)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        retainWhileLoading: true
                        cache: false
                    }

                    Text {
                        visible: !!cell.picture && cell.picture.missing
                        anchors.centerIn: parent
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: Style.label(cell.modelData)
                        color: root.st.text_dim
                        font.family: root.st.font_family
                        font.pixelSize: root.st.fs(-3)
                    }
                }

                // The row's own hand is under the picture, and it is all the mark a hand_cursor style has.
                Loader {
                    x: 3
                    anchors.verticalCenter: parent.verticalCenter
                    active: cell.selected && root.st.hand_cursor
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
                    text: (cell.selected && root.st.row_cursor !== "" && !root.st.hand_cursor ? root.st.row_cursor + " " : "") + Style.label(cell.modelData)
                    color: cell.fg(cell.is_active || cell.selected ? root.st.text_strong : root.st.text_dim)
                    font.family: root.st.font_family
                    font.pixelSize: root.st.fs(-3)
                    font.bold: cell.is_active
                }

                        // The style's ON toggle form, so the applied style never shares a mark with the cursor.
                        Loader {
                            id: tag
                            active: cell.is_active
                            anchors.right: parent.right
                            anchors.rightMargin: root.pad + 1
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: tag.item ? (root.name_height + root.pad - tag.item.height) / 2 : 0

                            sourceComponent: Rectangle {
                                id: mark
                                readonly property string form: root.st.toggle_form
                                readonly property bool outlined: mark.form === "box" || mark.form === "pill"
                                readonly property color ink: cell.fg(root.st.toggle_on)
                                // On a narrow card the mark keeps its shape and drops the word.
                                readonly property bool cramped: name_text.implicitWidth + word_metrics.advanceWidth + root.pad * 2 + 20 > cell.width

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
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.picked(cell.index)
            }
        }
    }

    WheelStepper {
        id: wheel_stepper
    }

    // Clicks pass through to the cells. The wheel is the mouse's way to the styles off either end.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            const notches = wheel_stepper.consume_event(wheel);
            // Wheel down reports a negative delta and means later.
            if (notches !== 0) root.stepped(-notches);
            wheel.accepted = true;
        }
    }
}
