import QtQuick
import "FrameOutline.js" as Outline

// Static scanlines cut row by row to a panel's outline, inside its `border`, so none show past a rounded or notched
// corner (the scanline_clip token).
DrawerTexture {
    id: root

    // A FrameOutline.js shape the size of the panel.
    required property var shape
    property real border: 0

    layout: ({ surface: { width: root.shape.w, height: root.shape.h } })
    loop: Outline.fill_outline(root.shape, root.border)
    matrix: Qt.matrix4x4()
    phase: ({ dither_x: 0, dither_y: 0, first_scanline: root.border })
}
