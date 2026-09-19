pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root
    property var images: []
    property string query: ""
    property bool favoritesOnly: false
    property int selectedId: -1
    property bool loading: false
    property string error: ""
    property int scanTicket: 0
    property bool updating: false
    property int nextId: 0
    property var ids: ({})
    readonly property var rendered: ImageRenderService.rendered
    readonly property var renderErrors: ImageRenderService.renderErrors
    readonly property var queued: ImageRenderService.queued
    readonly property var inFlight: ImageRenderService.inFlight
    readonly property int activeRenders: ImageRenderService.activeRenders
    readonly property int renderRevision: ImageRenderService.revision
    readonly property var filtered: images.filter(item => (!favoritesOnly || Preferences.favorites.includes(item.path)) && item.name.toLowerCase().includes(query.trim().toLowerCase()))
    readonly property int currentIndex: filtered.findIndex(item => item.id === selectedId)
    readonly property var selected: images.find(item => item.id === selectedId) || null
    readonly property bool empty: filtered.length === 0
    readonly property string selectedPreview: selected ? imageUrl(selected, "preview") : ""
    readonly property string selectedError: selected ? imageError(selected, "preview") : ""
    readonly property int renderedThumbCount: {
        const revision = renderRevision;
        return Object.keys(rendered).filter(key => key.endsWith(":thumb")).length;
    }
    readonly property int queuedThumbCount: queued.filter(job => job.kind === "thumb").length

    function imageUrl(item, kind) {
        const revision = renderRevision;
        return ImageRenderService.imageUrl(item, kind);
    }
    function imageError(item, kind) {
        const revision = renderRevision;
        return ImageRenderService.imageError(item, kind);
    }
    function refresh() {
        if (!Preferences.ready || loading) return;
        const ticket = ++scanTicket;
        loading = true;
        error = "";
        ImageRenderService.reset();
        Backend.request("scan", {}, result => {
            if (ticket !== scanTicket) return;
            loading = false;
            if (!result.ok) { error = result.error; return; }
            const wanted = selected?.path || Preferences.selectedPath;
            updating = true;
            images = result.items.map(item => {
                if (ids[item.path] === undefined) ids[item.path] = nextId++;
                return Object.assign({id: ids[item.path]}, item);
            });
            // Recover externally deleted cache files when reopening the picker.
            ImageRenderService.reset();
            selectedId = images.find(item => item.path === wanted)?.id ?? -1;
            updating = false;
            reconcile();
            requestSelected();
        }, {recover: true});
    }
    function requestImage(item, kind, retry, priority) {
        ImageRenderService.requestImage(item, kind, retry, priority);
    }
    function requestSelected() {
        // null clears pending previews when filtering removes the selection.
        requestImage(selected, "preview", false, -1);
    }
    function retryPreview() { requestImage(selected, "preview", true, -1); }
    function favorite(item) { return !!item && Preferences.favorites.includes(item.path); }
    function select(id) {
        const item = filtered.find(item => item.id === id);
        if (!item) return;
        selectedId = id;
        Preferences.selectedPath = item.path;
    }
    function move(delta) {
        const next = currentIndex + delta;
        if (next >= 0 && next < filtered.length) select(filtered[next].id);
    }
    function random() {
        const other = filtered.filter(item => item.id !== selectedId);
        if (other.length) select(other[Math.floor(Math.random() * other.length)].id);
    }
    function clearFilters() { query = ""; favoritesOnly = false; }
    function reconcile() {
        if (updating) return;
        if (!filtered.length) selectedId = -1;
        else if (!filtered.some(item => item.id === selectedId)) select(filtered[0].id);
    }
    onFilteredChanged: reconcile()
    onSelectedChanged: requestSelected()
    Connections {
        target: Backend
        function onErrorChanged() {
            if (Backend.error) root.error = Backend.error;
        }
    }
    Connections {
        target: Preferences
        function onReadyChanged() { if (Preferences.ready && Picker.shown) root.refresh(); }
    }
}
