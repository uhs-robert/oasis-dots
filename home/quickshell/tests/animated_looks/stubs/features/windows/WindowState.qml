pragma Singleton
import Quickshell

Singleton {
    property var toplevels: []

    function find(address) {
        return toplevels.find(t => t.address === address) || null;
    }

    function icon_for(toplevel) {
        return "";
    }

    function close(address) {}
}
