import QtQuick

// A Repeater's model of keys, each row { ws_key }, brought to a new list by inserts, moves and removals, so the
// delegates of the keys that stay are not rebuilt.
ListModel {
    id: root

    function sync(keys) {
        for (let i = root.count - 1; i >= 0; i--) {
            if (keys.indexOf(root.get(i).ws_key) < 0) root.remove(i);
        }
        keys.forEach((key, i) => {
            for (let held = i; held < root.count; held++) {
                if (root.get(held).ws_key !== key) continue;
                if (held !== i) root.move(held, i, 1);
                return;
            }
            root.insert(i, { ws_key: key });
        });
    }
}
