import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.features.popups.frames

// Joining a secured network: its header card, then the password field with its show/hide mark.
ColumnLayout {
    id: root

    property var st
    // Off where the popup already heads the view with the network.
    property bool show_card: true
    property string target_name: ""
    // 0 to 1.
    property real target_strength: 0
    property string target_security: ""
    property string text: ""
    property bool reveal: false
    property string status_text: ""
    property bool active: false

    signal edited(string t)
    signal toggle_reveal()
    signal submit()
    signal cancel()

    spacing: Math.round(Style.px(10))

    NetHeaderCard {
        visible: root.show_card
        Layout.fillWidth: true
        st: root.st
        state_word: "Join"
        name: root.target_name
        strength: root.target_strength
        security: root.target_security
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Math.round(Style.px(4))

        Text {
            text: "Password"
            color: root.st.text_muted
            font.family: root.st.label_font_family
            font.pixelSize: root.st.fs(-3)
            font.capitalization: root.st.label_caps || root.st.caps_tracking > 0 ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: root.st.label_caps || root.st.caps_tracking > 0 ? 1 : 0
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(Style.px(32))
            radius: Style.radius(4)
            color: Qt.alpha(Style.pal.bg_surface, 0.6)
            border.width: 1
            border.color: root.st.selection_border.a > 0 ? root.st.selection_border : root.st.text_accent

            TextInput {
                id: password_input
                anchors.left: parent.left
                anchors.right: reveal_mark.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Math.round(Style.px(10))
                anchors.rightMargin: Math.round(Style.px(8))
                clip: true
                focus: root.active
                echoMode: root.reveal ? TextInput.Normal : TextInput.Password
                passwordCharacter: "\u25cf"
                color: root.st.text_strong
                // The hidden dots come from one bundled font: style fonts draw them at very different sizes.
                font.family: root.reveal ? root.st.mono_font : "Inter"
                font.pixelSize: root.reveal ? root.st.fs(-1) : root.st.fs(-2)
                font.letterSpacing: root.reveal ? 0 : 1
                text: root.text
                onTextChanged: root.edited(text)
                cursorDelegate: Rectangle {
                    visible: password_input.activeFocus
                    width: 2
                    color: root.st.caret_color
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab) {
                        root.toggle_reveal();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.submit();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        root.cancel();
                        event.accepted = true;
                    }
                }
            }

            // Open eye while the text is readable, struck through while it is dots.
            Text {
                id: reveal_mark
                anchors.right: parent.right
                anchors.rightMargin: Math.round(Style.px(10))
                anchors.verticalCenter: parent.verticalCenter
                text: root.reveal ? "\u{f0208}" : "\u{f0209}"
                color: root.reveal ? root.st.text_accent : root.st.text_muted
                font.family: root.st.font_family
                font.pixelSize: root.st.fs(1)

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    onClicked: root.toggle_reveal()
                }
            }
        }

        // One line for both, so a status never changes the popup's height.
        Text {
            text: root.status_text !== "" ? root.status_text : root.text.length === 1 ? "1 character" : root.text.length + " characters"
            color: root.st.text_muted
            font.family: root.st.font_family
            font.pixelSize: root.st.fs(-4)
        }
    }

    MenuFooter {
        Layout.fillWidth: true
        text: "Tab show/hide · Enter connect · Esc cancel"
    }
}
