import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// Where one style's gallery picture is: the owner's own shot, else the shipped one. Both files are watched, so a
// re-shot picture shows up without a restart.
Scope {
    id: root

    required property string style_name

    // "" while the files are still being looked for, and when there is no picture.
    readonly property string url: own.missing ? shipped.url : own.url
    readonly property bool missing: own.missing && shipped.missing

    // Loading is how a FileView tells that a file exists, which keeps Image from warning about each absent one.
    component Picture: FileView {
        id: file
        property int revision: 0
        property bool missing: false
        // The query only changes the URL: Image keeps what it has when given the same one again.
        readonly property string url: file.revision > 0 && !file.missing ? WallpaperSettings.url_of(file.path) + "?" + file.revision : ""
        watchChanges: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: {
            file.missing = false;
            file.revision++;
        }
        onLoadFailed: file.missing = true
    }

    Picture {
        id: own
        path: Paths.data_dir + "/style-previews/" + root.style_name + ".webp"
    }

    Picture {
        id: shipped
        path: Quickshell.shellPath("assets/style-previews/" + root.style_name + ".webp")
    }
}
