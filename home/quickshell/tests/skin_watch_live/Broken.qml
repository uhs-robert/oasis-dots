import QtQuick

// Throws a TypeError as soon as it loads, like a lock skin with a bad binding.
Item {
    readonly property var missing: undefined
    readonly property string label: missing.field
}
