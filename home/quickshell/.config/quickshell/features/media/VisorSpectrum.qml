pragma ComponentBehavior: Bound
import QtQuick
import qs.core
import qs.theme
import qs.styles.metroid.widgets
import "../../styles/metroid/widgets/Visor.js" as Visor

// The visor view's spectrum strip. It lies flat while nothing plays, and on battery, where cava does not run.
Item {
    id: root

    readonly property var st: Style.for_item(root)
    readonly property var colors: Visor.colors(root.st.pal)
    readonly property real u: Visor.unit(root.st.font_size)

    readonly property int bar_count: 28
    readonly property bool live: MediaState.playing && PowerSource.on_ac

    implicitHeight: 20 * root.u

    // The popup can open on a screen with no bar, so nothing else is guaranteed to be feeding cava.
    CavaViewer { active: root.visible }

    Rectangle {
        y: parent.height - 1
        width: parent.width
        height: 1
        color: root.colors.hair
        opacity: 0.6
    }

    Repeater {
        model: root.bar_count

        Rectangle {
            id: bar
            required property int index
            readonly property real step: root.width / root.bar_count
            readonly property real level: CavaState.levels[Math.floor(bar.index * CavaState.bar_count / root.bar_count)] || 0

            x: bar.index * bar.step + root.u
            y: root.height - 1 - height
            width: bar.step - 3 * root.u
            height: (root.live ? Math.max(2, bar.level * 18) : 2) * root.u
            color: root.live ? root.colors.title : root.colors.unlit

            Behavior on height {
                enabled: root.live && root.visible
                NumberAnimation { duration: 90 }
            }
        }
    }
}
