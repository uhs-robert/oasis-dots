import QtQuick
import qs.theme
import qs.features.weather

// The first weather alert as a red Pokémon text box: "Warning! A COASTAL FLOOD is approaching!"
TextBox {
    id: root

    signal clicked()

    readonly property var alert: WeatherState.alerts.length > 0 ? WeatherState.alerts[0] : null
    readonly property var parts: {
        const words = root.alert ? root.alert.event.trim().split(/\s+/) : [];
        const kinds = ["Warning", "Watch", "Advisory", "Statement", "Emergency", "Outlook"];
        const last = words.length > 1 && kinds.indexOf(words[words.length - 1]) >= 0 ? words.pop() : "Alert";
        return { kind: last, event: words.join(" ").toUpperCase() };
    }
    readonly property string until: root.alert && root.alert.ends ? WeatherState.fmt_location_time(new Date(root.alert.ends)) : ""

    // Set where the popup would not fit the screen: a long alert is shortened to keep the box at two lines.
    property bool compact: false
    readonly property string full_text: root.alert ? root.message(root.parts.event, true) : ""
    property string short_text: ""
    // What compact takes off the box's height; it reads the same whether compact or not, or the popup's fit would flip.
    property real optional_height: 0

    function message(event, with_until) {
        const shown = event.replace(/&/g, "&amp;").replace(/</g, "&lt;");
        return root.parts.kind + "! " + (/^[AEIOU]/.test(event) ? "An " : "A ") + "<font color=\"" + Theme.theme_label + "\">" + shown + "</font> is approaching!"
            + (with_until && root.until !== "" ? " It lasts until " + root.until + "." : "")
            + (WeatherState.alerts.length > 1 ? " (+" + (WeatherState.alerts.length - 1) + " more)" : "")
    }

    // The end time goes before any of the name does: the full name matters more, as a cut one can be hard to recognize.
    // Both are shortened here rather than by eliding the Text, which would drop the count of other alerts from the end.
    function fit_text() {
        if (!root.alert || probe.width <= 0) return;
        probe.text = root.full_text;
        const full_height = probe.implicitHeight;
        if (probe.lineCount > 2) {
            // Some wide fonts take more than two lines with no name at all; cutting further then saves nothing.
            probe.text = root.message("\u2026", false);
            const max_lines = Math.max(2, probe.lineCount);
            probe.text = root.message(root.parts.event, false);
            for (let length = root.parts.event.length - 1; probe.lineCount > max_lines && length >= 0; length--)
                probe.text = root.message(root.parts.event.slice(0, length).trim() + "\u2026", false);
        }
        root.short_text = probe.text;
        root.optional_height = full_height - probe.implicitHeight;
    }

    rich: true
    inner: Theme.theme_label
    outer: Theme.theme_label
    text: root.compact && root.alert ? root.short_text : root.full_text

    onFull_textChanged: root.fit_text()
    Component.onCompleted: root.fit_text()

    // Wraps as TextBox does, so it has to follow TextBox's text width and line height.
    Text {
        id: probe
        visible: false
        width: root.width - 28
        textFormat: Text.StyledText
        wrapMode: Text.Wrap
        font.family: root.st.font_family
        font.pixelSize: root.font_size
        lineHeight: 1.25
        // Watched here rather than on root: the probe's own width and font update after root's change signals.
        onWidthChanged: root.fit_text()
        onFontChanged: root.fit_text()
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
