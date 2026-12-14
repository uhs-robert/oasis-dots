#!/usr/bin/env python3
"""Fake tray apps for the shadow bar.

Registers StatusNotifierItems with the bar's StatusNotifierWatcher on the session bus named by
DBUS_SESSION_BUS_ADDRESS, most with a dbusmenu, and prints one line per dbusmenu Event, so a `clicked` line shows that
a menu pick reached the app. Only shadow.sh starts it, with the shadow's private bus.

Each app has its own bus connection, as real apps do: Quickshell drops only one item when a connection that
registered several goes away, so a shared connection would leave stale items behind.

With --window, Activate maps a small foot window whose app id is the item id, the way a real app hidden to the tray
shows its window when activated, so the bar's refocus has a window to find. A second Activate while it lives does
nothing, as a real app that already has a window would not map another.

SIGUSR1 gives every "Open" entry a new id and announces a new layout, so the bar rebuilds that entry the way a real
app's menu refresh does. SIGUSR2 closes the first app's connection, so its item leaves the tray as when an app quits.
"""

import argparse
import os
import shutil
import signal
import subprocess
import sys

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GLibUnix", "2.0")
from gi.repository import Gio, GLib, GLibUnix  # noqa: E402 - the version calls above must come first

V = GLib.Variant

ITEM_XML = """
<node>
  <interface name="org.kde.StatusNotifierItem">
    <method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <method name="ContextMenu"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
  </interface>
</node>
"""

MENU_XML = """
<node>
  <interface name="com.canonical.dbusmenu">
    <method name="GetLayout">
      <arg type="i" direction="in"/><arg type="i" direction="in"/><arg type="as" direction="in"/>
      <arg type="u" direction="out"/><arg type="(ia{sv}av)" direction="out"/>
    </method>
    <method name="GetGroupProperties">
      <arg type="ai" direction="in"/><arg type="as" direction="in"/><arg type="a(ia{sv})" direction="out"/>
    </method>
    <method name="GetProperty">
      <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/>
    </method>
    <method name="Event">
      <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/><arg type="u" direction="in"/>
    </method>
    <method name="AboutToShow"><arg type="i" direction="in"/><arg type="b" direction="out"/></method>
    <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
    <property name="Version" type="u" access="read"/>
    <property name="Status" type="s" access="read"/>
  </interface>
</node>
"""

# (id, title, icon, has a menu)
APPS = [
    ("betterbird", "Betterbird", "mail-unread", True),
    ("discord", "Discord", "internet-chat", True),
    ("steam", "Steam", "applications-games", True),
    ("nextcloud", "Nextcloud", "folder-cloud", False),
    ("syncthing", "Syncthing", "view-refresh", True),
    ("blueman", "Blueman", "bluetooth", False),
]


WITH_WINDOW = False


def label(text):
    return {"label": V("s", text)}


def new_menu(open_id, extra=0):
    """id -> (properties, child ids). Id 0 is the root; "Status" is a submenu. `extra` adds that many "Entry N" rows."""
    more = list(range(100, 100 + extra))
    return {
        **{i: (label(f"Entry {i - 99}"), []) for i in more},
        0: ({"children-display": V("s", "submenu")}, [open_id, 2, 3, 4, 5, *more, 8]),
        open_id: (label("Open"), []),
        2: ({"type": V("s", "separator")}, []),
        3: (label("Write message"), []),
        4: (
            {"label": V("s", "Notifications"), "toggle-type": V("s", "checkmark"), "toggle-state": V("i", 1)},
            [],
        ),
        5: ({"label": V("s", "Status"), "children-display": V("s", "submenu")}, [6, 7]),
        6: (label("Online"), []),
        7: (label("Away"), []),
        8: (label("Quit"), []),
    }


class Item:
    def __init__(self, conn, index, ident, title, icon, has_menu, extra=0):
        self.conn = conn
        self.path = f"/item{index}"
        self.ident = ident
        self.title = title
        self.icon = icon
        self.has_menu = has_menu
        self.revision = 1
        self.extra = extra
        self.window = None
        self.menu = new_menu(1, extra)
        item_info = Gio.DBusNodeInfo.new_for_xml(ITEM_XML)
        conn.register_object(self.path, item_info.interfaces[0], self.item_call, self.item_get, None)
        if has_menu:
            menu_info = Gio.DBusNodeInfo.new_for_xml(MENU_XML)
            conn.register_object(self.path + "/Menu", menu_info.interfaces[0], self.menu_call, self.menu_get, None)

    def item_get(self, _conn, _sender, _path, _iface, name):
        return {
            "Category": V("s", "ApplicationStatus"),
            "Id": V("s", self.ident),
            "Title": V("s", self.title),
            "Status": V("s", "Active"),
            "IconName": V("s", self.icon),
            "Menu": V("o", self.path + "/Menu" if self.has_menu else "/NO_DBUSMENU"),
            "ItemIsMenu": V("b", False),
        }.get(name)

    def item_call(self, _conn, _sender, _path, _iface, method, _params, invocation):
        print("item", self.ident, method, flush=True)
        if method == "Activate" and WITH_WINDOW:
            self.map_window()
        invocation.return_value(None)

    def map_window(self):
        if self.window and self.window.poll() is None:
            return
        self.window = subprocess.Popen(
            ["foot", "--app-id", self.ident, "--title", self.title, "sleep", "infinity"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        print("window", self.ident, "mapped by foot pid", self.window.pid, flush=True)

    def layout(self, node):
        props, kids = self.menu[node]
        return (node, props, [V("(ia{sv}av)", self.layout(k)) for k in kids])

    def menu_get(self, _conn, _sender, _path, _iface, name):
        return V("u", 3) if name == "Version" else V("s", "normal")

    def menu_call(self, _conn, _sender, _path, _iface, method, params, invocation):
        args = params.unpack()
        if method == "GetLayout":
            node = args[0] if args[0] in self.menu else 0
            invocation.return_value(V("(u(ia{sv}av))", (self.revision, self.layout(node))))
        elif method == "AboutToShow":
            invocation.return_value(V("(b)", (True,)))
        elif method == "Event":
            node, event = args[0], args[1]
            text = self.menu[node][0].get("label", V("s", "")).unpack() if node in self.menu else "?"
            print("event", self.ident, node, repr(text), event, flush=True)
            invocation.return_value(None)
        elif method == "GetGroupProperties":
            props = [(i, self.menu[i][0]) for i in args[0] if i in self.menu]
            invocation.return_value(V("(a(ia{sv}))", (props,)))
        elif method == "GetProperty":
            invocation.return_value(V("(v)", (V("s", ""),)))
        else:
            invocation.return_value(None)

    def relayout(self):
        if not self.has_menu:
            return
        open_id = 9 if 1 in self.menu else 1
        self.menu = new_menu(open_id, self.extra)
        self.revision += 1
        self.conn.emit_signal(
            None, self.path + "/Menu", "com.canonical.dbusmenu", "LayoutUpdated", V("(ui)", (self.revision, 0))
        )
        print("relayout", self.ident, "open is now id", open_id, flush=True)


def main():
    parser = argparse.ArgumentParser(description="Fake tray apps for the shadow bar")
    parser.add_argument("--items", type=int, default=6, choices=range(1, len(APPS) + 1), help="how many apps")
    parser.add_argument("--long", type=int, default=0, help="extra menu entries on the first app, for a menu taller than the screen")
    parser.add_argument("--window", action="store_true", help="Activate maps a foot window with the item id as app id")
    args = parser.parse_args()
    global WITH_WINDOW
    WITH_WINDOW = args.window
    if WITH_WINDOW and not shutil.which("foot"):
        print("fake_tray: --window needs foot on PATH", file=sys.stderr)
        return 2

    # The one thing this script must never do is register tray apps on the owner's session bus.
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
    if not runtime or os.path.realpath(runtime).startswith("/run/user/") or bus != f"unix:path={runtime}/bus":
        print(f"fake_tray: refusing bus '{bus}' outside a private runtime dir ('{runtime}')", file=sys.stderr)
        return 2

    flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
    items = [Item(Gio.DBusConnection.new_for_address_sync(bus, flags, None, None), i, *APPS[i], extra=args.long if i == 0 else 0) for i in range(args.items)]
    for item in items:
        item.conn.call_sync(
            "org.kde.StatusNotifierWatcher",
            "/StatusNotifierWatcher",
            "org.kde.StatusNotifierWatcher",
            "RegisterStatusNotifierItem",
            V("(s)", (item.path,)),
            None,
            Gio.DBusCallFlags.NONE,
            -1,
            None,
        )
    loop = GLib.MainLoop()

    def on_relayout():
        for item in items:
            item.relayout()
        return GLib.SOURCE_CONTINUE

    GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, on_relayout)

    def on_drop():
        if items:
            item = items.pop(0)
            item.conn.close_sync(None)
            print("dropped", item.ident, flush=True)
        return GLib.SOURCE_CONTINUE

    GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR2, on_drop)
    GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, lambda: loop.quit() or GLib.SOURCE_REMOVE)
    # shadow.sh waits for this line and may signal right after it, so it comes once the handlers are in.
    print("registered", args.items, flush=True)
    loop.run()
    return 0


if __name__ == "__main__":
    sys.exit(main())
