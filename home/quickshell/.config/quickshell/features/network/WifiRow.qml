import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import qs.ui.menu
import qs.theme
import qs.styles.nes.widgets as Nes
import qs.styles.snes.widgets as Snes
import qs.styles.ps2.widgets as Ps2
import qs.styles.goldeneye.widgets as Goldeneye
import "Network.js" as Net

MenuRow {
    id: root

    required property var modelData
    required property int index

    property var popup_st
    property bool link_watch: false
    property bool codec: false
    property bool ps2: false

    readonly property bool is_advanced: !!root.modelData.advanced

    signal activated()

    height: Style.px(24)

    // False where the style draws signal its own way: NES, SNES, PS1, PS2 and GoldenEye.
    readonly property bool stock_signal: !signal_art.view && root.popup_st.console_views !== "snes" && !root.link_watch && !root.codec && !root.ps2

    FontMetrics {
        id: percent_metrics
        font.family: root.popup_st.font_family
        font.pixelSize: root.popup_st.fs(-3)
    }

    Loader {
        active: root.ps2
        anchors.fill: parent
        z: -1
        sourceComponent: Ps2.Block {
            selected: root.selected
            radius: 4
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 6 + root.inset
        anchors.rightMargin: 6 + root.key_space
        spacing: 6

        // NES signal art in place of the glyph; SNES puts its gauge at the row's end.
        Loader {
            id: signal_art
            readonly property Component view: ({ nes: nes_signal })[root.popup_st.console_views] || null
            active: !root.is_advanced && !!view
            visible: active
            sourceComponent: view

            Component {
                id: nes_signal
                Nes.CoinMeter {
                    size: 12
                    value: root.modelData.signalStrength || 0
                }
            }
        }

        Goldeneye.SegmentStrip {
            visible: root.link_watch && !root.is_advanced
            value: root.modelData.signalStrength || 0
        }

        // Transparent rather than hidden on "Advanced…", which keeps it on the names' indent.
        SignalSteps {
            visible: root.stock_signal
            opacity: root.is_advanced ? 0 : 1
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 6
            st: root.popup_st
            strength: root.modelData.signalStrength || 0
            on_color: root.fg(root.modelData.connected ? root.popup_st.text_primary : root.popup_st.meter_on)
            off_color: root.selected && root.popup_st.selection_inverse ? Qt.alpha(root.popup_st.selection_fg, 0.3) : root.popup_st.meter_off
        }

        // The codec (PS1) and PS2 rows keep the glyph.
        Text {
            visible: !root.is_advanced && (root.codec || root.ps2)
            text: Net.signal_glyph(root.modelData.signalStrength || 0)
            color: root.fg(root.modelData.connected ? root.popup_st.text_primary : root.popup_st.text_fg)
            font.family: root.popup_st.font_family
            font.pixelSize: root.popup_st.fs(-1)
        }

        RowLabel {
            Layout.fillWidth: true
            elide: Text.ElideRight
            label: root.is_advanced ? "Advanced…" : root.modelData.name
            color: root.fg(root.modelData.connected ? root.popup_st.text_accent : root.popup_st.text_fg)
            font.family: root.popup_st.font_family
            font.pixelSize: root.popup_st.fs(-1)
        }

        Text {
            visible: (root.codec || root.popup_st.console_views === "nes" || root.stock_signal) && !root.is_advanced
            // A fixed slot, so the percentages beside the meters form a column.
            Layout.preferredWidth: root.stock_signal ? percent_metrics.advanceWidth("100%") : -1
            Layout.rightMargin: root.stock_signal ? 4 : 0
            horizontalAlignment: Text.AlignRight
            text: Math.round((root.modelData.signalStrength || 0) * 100) + "%"
            color: root.fg(root.popup_st.text_muted)
            font.family: root.popup_st.font_family
            font.pixelSize: root.popup_st.fs(-3)
        }

        Text {
            readonly property bool shown: !root.is_advanced && root.modelData.security !== WifiSecurityType.Open
            visible: shown || (root.stock_signal && !root.is_advanced)
            opacity: shown ? 1 : 0
            text: ""
            color: root.fg(root.popup_st.text_muted)
            font.family: root.popup_st.font_family
            font.pixelSize: root.popup_st.fs(-2)
        }

        Text {
            readonly property bool shown: !root.is_advanced && root.modelData.known
            visible: shown || (root.stock_signal && !root.is_advanced)
            opacity: shown ? 1 : 0
            text: ""
            color: root.fg(root.popup_st.text_muted)
            font.family: root.popup_st.font_family
            font.pixelSize: root.popup_st.fs(-2)
        }

        Loader {
            active: !root.is_advanced && root.popup_st.console_views === "snes"
            visible: active
            Layout.preferredWidth: Style.px(36)
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: Snes.SnesGauge {
                implicitHeight: 7
                value: root.modelData.signalStrength || 0
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.activated()
    }
}
