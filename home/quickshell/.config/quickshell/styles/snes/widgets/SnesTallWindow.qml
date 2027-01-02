import QtQuick
import qs.theme

// The SnesWindow behind a tall area full of small text (the Settings columns, the overview's monitor groups). The popup
// cards' top leaves muted text there at 2:1, and the gradient starts soft enough for the selected monitor's label
// (text_primary) to keep 4.5:1.
SnesWindow {
    top_color: Qt.tint(Theme.bg_crust, Qt.alpha(Theme.theme_primary_strong, 0.34))
}
