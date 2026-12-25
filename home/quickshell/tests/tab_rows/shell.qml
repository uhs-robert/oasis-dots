import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.ui.menu

// Harness shell for run.py: opens chip rows inside a column that starts at no width, as a popup does, then saves how
// many rows each split into to result.json under $XDG_STATE_HOME, and quits.
ShellRoot {
    id: root

    function take(label) {
        return { wide: chips.row_count, narrow: tight.row_count };
    }

    function act(name, value) {
        if (name === "open") {
            column.width = 360;
            tight_column.width = 120;
        }
    }

    FileView {
        id: result_file
        path: Quickshell.env("XDG_STATE_HOME") + "/result.json"
        atomicWrites: true
        printErrors: false
        onSaved: Qt.quit()
        onSaveFailed: Qt.quit()
    }

    FloatingWindow {
        implicitWidth: 500
        implicitHeight: 300

        ColumnLayout {
            id: column
            width: 0

            TabRows {
                id: chips
                Layout.fillWidth: true
                chips: true
                labels: ["Networks", "Details", "Saved"]
            }
        }

        ColumnLayout {
            id: tight_column
            y: 100
            width: 0

            TabRows {
                id: tight
                Layout.fillWidth: true
                chips: true
                labels: chips.labels
            }
        }
    }

    Sequencer {
        active: true
        act: (name, value) => root.act(name, value)
        take: label => root.take(label)
        steps: [["wait", 200], ["open"], ["wait", 300], ["sample", "open"]]
        onFinished: result => result_file.setText(JSON.stringify(result))
    }
}
