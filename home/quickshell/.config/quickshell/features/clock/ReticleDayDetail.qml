import QtQuick
import QtQuick.Layouts
import qs.ui.keys
import qs.theme
import qs.ui.grid

// The chosen event at day level: a boxed WHEN, JOIN, WHERE and GUESTS list, then the Join, View and Edit buttons.
// A view over ClockPopup's state (`popup`): the keys stay the popup's, a click calls the same functions.
ColumnLayout {
    id: root

    property var popup: null
    readonly property var event: root.popup ? root.popup.chosen_event : null
    // Four lines always, so the box keeps one height from one event to the next.
    readonly property var lines: {
        const e = root.event;
        if (!e) return [];
        const when = (e.all_day ? "All day" : TimeFormat.format(Timezones.shift(new Date(e.start_ms))) + " - " + TimeFormat.format(Timezones.shift(new Date(e.end_ms))) + " " + (Timezones.abbrevs[Timezones.index] || "")) + (e.status === "tentative" ? " / tentative" : "");
        return [
            { label: "When", text: when },
            { label: "Join", text: root.popup.join_label(e) },
            { label: "Where", text: e.location },
            { label: "Guests", text: [e.organizer, e.guests > 0 ? e.guests + (e.guests === 1 ? " guest" : " guests") : ""].filter(t => t !== "").join(" / ") }
        ];
    }

    spacing: Math.round(Style.px(8))

    Item {
        Layout.fillWidth: true
        implicitHeight: rows.implicitHeight + Math.round(Style.px(20)) + 2 * box.ring

        GridTile {
            id: box
            anchors.fill: parent
            kind: "detail"
        }

        ColumnLayout {
            id: rows
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.round(Style.px(10)) + box.ring
            spacing: Math.round(Style.px(3))

            Repeater {
                model: root.lines

                RowLayout {
                    id: line
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Math.round(Style.px(12))

                    Text {
                        Layout.preferredWidth: Math.round(Style.px(54))
                        text: Style.grid_cased(line.modelData.label)
                        color: Style.text_muted
                        font.family: Style.grid_label_font
                        font.pixelSize: Style.fs(-5)
                        font.letterSpacing: Style.grid_tracking
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        textFormat: Text.PlainText
                        maximumLineCount: 1
                        elide: Text.ElideRight
                        // An empty line keeps its row, so the box does not change height.
                        text: Style.grid_all_cased(line.modelData.text || " ")
                        color: Style.text_fg
                        font.family: Style.number_font
                        font.pixelSize: Style.fs(-3)
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(8))

        KeyedButton {
            in_grid: true
            key: "↵"
            label: "Join"
            active: true
            onActivated: root.popup.open_event()
        }

        KeyedButton {
            in_grid: true
            key: "o"
            label: "View"
            onActivated: root.popup.view_in_calendar()
        }

        KeyedButton {
            in_grid: true
            key: "e"
            label: "Edit"
            onActivated: root.popup.edit_in_calendar()
        }

        Item { Layout.fillWidth: true }
    }
}
