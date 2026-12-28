import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.audio
import qs.features.popups

// The yes/no prompt for a Power action, shared by the Start menu and the keybind popup, or for any question
// (the confirm card) when `question` is set.
RowLayout {
    id: root

    property var st: Style.for_item(root)
    property string action: ""
    // Fills the row's width and wraps, so the row needs a width of its own.
    property string question: ""
    readonly property bool asks_question: root.question !== ""
    signal confirmed()
    signal cancelled()

    spacing: 12

    // False for the double-click interval after a question appears. It takes the list's place under the pointer and the
    // keys, so without this the second half of a double-click or double Enter answers it.
    property bool armed: false
    function rearm() {
        root.armed = false;
        if (root.visible) arm_timer.restart();
        else arm_timer.stop();
    }
    onVisibleChanged: root.rearm()
    onActionChanged: root.rearm()
    onQuestionChanged: root.rearm()
    Component.onCompleted: root.rearm()
    // A popup keeps this item visible while its window is hidden, so showing it again is only seen here.
    Connections {
        target: Popups
        function onOpen_nameChanged() { root.rearm(); }
    }

    Timer {
        id: arm_timer
        interval: Qt.styleHints.mouseDoubleClickInterval
        onTriggered: root.armed = true
    }

    // The Start grid asks for the tiles in any style, a console style's included (`grid`); otherwise console styles keep their own views even when they borrow the Reticle layout, as the callers gate it.
    property bool grid: false
    readonly property bool reticle_layout: root.grid || (Style.popup_layout === "reticle" && root.st.console_views === "")
    readonly property bool watch: root.st.confirm_layout === "watch" && !root.reticle_layout
    readonly property var words: ({ lock: "LOCK", logout: "LOG OUT", reboot: "RESTART", poweroff: "POWER OFF" })

    function confirm() {
        ThemeAudio.play("confirm");
        root.confirmed();
    }

    function cancel() {
        ThemeAudio.play("cancel");
        root.cancelled();
    }

    function handle_key(event) {
        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
        // A held Enter outlasts any interval, so repeats never answer.
        if (enter && (event.isAutoRepeat || !root.armed)) {
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Y || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.confirm();
        else if (event.key === Qt.Key_N || event.key === Qt.Key_Escape || event.key === Qt.Key_Backspace) root.cancel();
        else return;
        event.accepted = true;
    }

    ReticlePowerConfirm {
        visible: root.reticle_layout
        enabled: root.armed
        in_grid: root.grid
        Layout.fillWidth: true
        action: root.action
        question: root.question
        onConfirmed: root.confirm()
        onCancelled: root.cancel()
    }

    ColumnLayout {
        visible: root.watch
        enabled: root.armed
        Layout.fillWidth: root.asks_question
        spacing: 10

        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: root.asks_question
            Layout.minimumWidth: 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.asks_question ? root.question.toUpperCase() : "ENTER AGAIN TO " + (root.words[root.action] || "CONTINUE")
            color: Style.pal.error
            font.family: root.st.title_font_family
            font.pixelSize: root.st.fs(-5)
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10

            Repeater {
                model: [{ label: "CONFIRM", on: true }, { label: "CANCEL", on: false }]

                Rectangle {
                    id: box
                    required property var modelData
                    implicitWidth: box_label.implicitWidth + 24
                    implicitHeight: 28
                    color: box.modelData.on ? root.st.selection_bg : "transparent"
                    border.width: 1
                    border.color: box.modelData.on ? root.st.selection_border : Qt.alpha(root.st.selection_border, 0.4)

                    Text {
                        id: box_label
                        anchors.centerIn: parent
                        text: box.modelData.label
                        color: box.modelData.on ? root.st.text_strong : root.st.text_fg
                        font.family: root.st.title_font_family
                        font.pixelSize: root.st.fs(-3)
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: box.modelData.on ? root.confirm() : root.cancel()
                    }
                }
            }
        }
    }

    Text {
        visible: !root.watch && !root.reticle_layout
        Layout.fillWidth: root.asks_question
        Layout.minimumWidth: 0
        wrapMode: Text.Wrap
        text: root.asks_question ? root.question : (Power.glyphs[root.action] || "") + " " + (Power.labels[root.action] || "") + "?"
        color: root.asks_question ? root.st.text_fg : Power.color(root.action, root.st) || root.st.text_fg
        font.family: root.st.font_family
        font.pixelSize: root.st.font_size
    }

    Text {
        visible: !root.watch && !root.reticle_layout
        text: "Yes"
        color: Style.pal.ok
        font.family: root.st.font_family
        font.pixelSize: root.st.font_size

        MouseArea {
            anchors.fill: parent
            enabled: root.armed
            onClicked: root.confirm()
        }
    }

    Text {
        visible: !root.watch && !root.reticle_layout
        text: "No"
        color: Style.pal.error
        font.family: root.st.font_family
        font.pixelSize: root.st.font_size

        MouseArea {
            anchors.fill: parent
            enabled: root.armed
            onClicked: root.cancel()
        }
    }
}
