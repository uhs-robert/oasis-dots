import QtQuick
import qs.theme
import "Visor.js" as Visor

// Text in the Metroid dials widgets. `size` is px at the default text size, `tone` a Visor.js colour role, and `digits` the number
// font. A `baseline_at` of 0 or more places the baseline at that y, which is how the drawings give positions.
Text {
    id: root

    readonly property var st: Style.for_item(root)

    property real size: 14
    property string tone: "text"
    property real tracking: 0
    property bool digits: false
    // 0 keeps the font's own weight. The number font is variable, so the weight is set on its axis too.
    property int weight: 0
    property real baseline_at: -1

    Binding on y {
        when: root.baseline_at >= 0
        value: root.baseline_at - root.baselineOffset
    }

    textFormat: Text.PlainText
    color: Visor.colors(root.st.pal)[root.tone]
    font.family: root.digits ? root.st.number_font : root.st.font_family
    font.pixelSize: Visor.text_px(root.size, root.st.font_size)
    font.weight: root.weight > 0 ? root.weight : Font.Normal
    font.variableAxes: root.weight > 0 ? ({ wght: root.weight }) : ({})
    font.letterSpacing: root.tracking * Visor.unit(root.st.font_size)
}
