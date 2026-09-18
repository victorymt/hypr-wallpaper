pragma Singleton
import QtQuick
import Quickshell
import qs.services
import "../data/Wallpapers.js" as Data

Singleton {
    id: root
    readonly property var images: Data.entries
    readonly property string assetRoot: Quickshell.env("HYPR_WALLPAPER_ASSETS") || Quickshell.shellPath("../assets")
    property string query: ""
    property bool favoritesOnly: false
    property int selectedId: 2
    readonly property var filtered: images.filter(item => (!favoritesOnly || Preferences.favorites.includes(item.id)) && item.name.toLowerCase().includes(query.trim().toLowerCase()))
    readonly property int currentIndex: filtered.findIndex(item => item.id === selectedId)
    readonly property var selected: images.find(item => item.id === selectedId) || null
    readonly property bool empty: filtered.length === 0

    function asset(path) {
        return "file://" + assetRoot + "/" + path.slice("assets/".length);
    }
    function select(id) {
        if (!filtered.some(item => item.id === id))
            return;
        selectedId = id;
        Preferences.selectedId = id;
    }
    function move(delta) {
        const next = currentIndex + delta;
        if (next >= 0 && next < filtered.length)
            select(filtered[next].id);
    }
    function random() {
        const other = filtered.filter(item => item.id !== selectedId);
        if (other.length)
            select(other[Math.floor(Math.random() * other.length)].id);
    }
    function clearFilters() {
        query = "";
        favoritesOnly = false;
    }
    function reconcile() {
        // Read the new list directly; derived bindings may still hold old values
        // while filteredChanged is being delivered.
        if (filtered.length === 0)
            selectedId = -1;
        else if (!filtered.some(item => item.id === selectedId))
            select(filtered[0].id);
    }
    onFilteredChanged: reconcile()
    Connections {
        target: Preferences
        function onReadyChanged() {
            if (Preferences.ready)
                root.select(Preferences.selectedId);
        }
    }
    Component.onCompleted: {
        if (Preferences.ready)
            select(Preferences.selectedId);
    }
}
