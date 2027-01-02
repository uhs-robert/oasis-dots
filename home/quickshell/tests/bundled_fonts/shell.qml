import QtQuick
import Quickshell
import Quickshell.Io
import "FontFiles.js" as FontFiles

// Harness shell for run.py: registers the families run.py names the way BundledFonts does, saves the style each
// requested weight resolves to into result.json under $XDG_STATE_HOME, and quits.
ShellRoot {
    id: root

    readonly property var families: JSON.parse(Quickshell.env("FONT_FAMILIES"))
    readonly property var files: [].concat(...root.families.map(family => FontFiles.family_files[family]))
    property int loaded: 0

    Instantiator {
        model: root.files
        delegate: FontLoader {
            required property string modelData
            source: Qt.resolvedUrl("fonts/" + modelData)
            Component.onCompleted: if (status === FontLoader.Ready) root.loaded++
        }
    }

    Text {
        id: sample
        text: "Sample"
    }

    onLoadedChanged: if (root.loaded === root.files.length) Qt.callLater(root.save)

    function save() {
        const result = {};
        for (const family of root.families) {
            sample.font.family = family;
            result[family] = {};
            for (const weight of [Font.Light, Font.Normal, Font.Medium, Font.DemiBold, Font.Bold, Font.ExtraBold, Font.Black]) {
                sample.font.weight = weight;
                result[family][weight] = sample.fontInfo.styleName;
            }
        }
        result_file.setText(JSON.stringify(result));
        Qt.quit();
    }

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        blockWrites: true
        printErrors: false
    }
}
