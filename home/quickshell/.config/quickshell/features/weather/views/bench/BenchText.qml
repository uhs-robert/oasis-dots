import QtQuick
import qs.theme

Text {
    property int size: -4

    color: Style.text_fg
    font.family: Style.font_family
    font.pixelSize: Style.fs(size)
}
