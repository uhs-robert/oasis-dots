import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.updates
import qs.features.bar

BarModule {
    id: root
    module_name: "updates"
    hover_popup: true

    readonly property int official_count: UpdatesState.official.length
    readonly property int aur_count: UpdatesState.aur.length

    readonly property bool off: UpdatesState.reminders_off

    // The plate behind the icon, so a line of it under the slash cuts the slash out of the icon. No gap where no plate
    // is drawn (none, underline, brackets), on lualine (a cell's fill depends on its lit state, which the module cannot
    // read) and on translucent islands (no pixel may be filled twice, see the bar README).
    readonly property color gap_fill: Style.island_filled && !Style.bar_lualine && !Style.islands_translucent ? root.island_color : "transparent"

    // While off the module stays as a quiet icon, even at zero updates or after a failed check.
    shown: UpdatesState.available && (root.off || UpdatesState.total > 0 || UpdatesState.error !== "")
    implicitWidth: shown ? row.implicitWidth : 0
    implicitHeight: row.implicitHeight

    tooltip_text: {
        if (root.off) return "Update reminders are off\nPress t in the popup to turn them on";
        const lines = ["Official: " + root.official_count, "AUR: " + root.aur_count];
        if (UpdatesState.checking) lines.push("Checking…");
        else if (UpdatesState.error) lines.push(UpdatesState.error);
        return lines.join("\n");
    }

    ModuleRow {
        id: row
        vertical: root.vertical
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        spacing: root.vertical ? 4 : 10

        BadgedGlyph {
            Layout.alignment: root.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            vertical: root.vertical
            cross: root.cross
            visible: !root.off && (root.compact ? UpdatesState.total > 0 : root.official_count > 0)
            icon_name: "updates"
            icon_variant: "official"
            glyph: "󰮯"
            count: String(root.compact ? UpdatesState.total : root.official_count)
            icon_body: Style.bar_updates_body
            icon_accent: Style.bar_updates_accent
        }

        BadgedGlyph {
            Layout.alignment: root.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            vertical: root.vertical
            cross: root.cross
            visible: !root.off && !root.compact && root.aur_count > 0
            icon_name: "updates"
            icon_variant: "aur"
            glyph: "󰏗"
            count: String(root.aur_count)
            icon_body: Style.bar_updates_body
            icon_accent: Style.bar_updates_accent
        }

        BadgedGlyph {
            id: off_badge
            Layout.alignment: root.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            vertical: root.vertical
            cross: root.cross
            visible: root.off
            icon_name: "updates"
            icon_variant: "off"
            glyph: "󰮯"
            tint: Theme.fg_dim
            // Only the Nerd Font glyph needs a slash: each icon set draws its own off state.
            slashed: !off_badge.glyph_item.drawn
            gap_color: root.gap_fill
        }

        // A failed check with no counts would otherwise leave an empty, clickable gap.
        BadgedGlyph {
            Layout.alignment: root.vertical ? Qt.AlignHCenter : Qt.AlignVCenter
            vertical: root.vertical
            cross: root.cross
            visible: !root.off && root.official_count === 0 && root.aur_count === 0 && UpdatesState.error !== ""
            icon_name: "updates"
            icon_variant: "official"
            glyph: "󰮯"
            count: "!"
            tint: Theme.warning
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                UpdatesState.refresh();
            } else {
                root.toggle_popup();
            }
        }
    }
}
