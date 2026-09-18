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
    property var rendered: ({})
    property var renderErrors: ({})
    property var queued: []
    property var inFlight: ({})
    property int activeRenders: 0
    property int renderRevision: 0
    property int nextJobSequence: 0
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
        return rendered[item.key + ":" + kind] || "";
    }
    function imageError(item, kind) {
        const revision = renderRevision;
        return item.error || renderErrors[item.key + ":" + kind] || "";
    }
    function refresh() {
        if (!Preferences.ready || loading) return;
        const ticket = ++scanTicket;
        loading = true;
        error = "";
        queued = [];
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
            rendered = ({});
            renderErrors = ({});
            ++renderRevision;
            selectedId = images.find(item => item.path === wanted)?.id ?? -1;
            updating = false;
            reconcile();
            requestSelected();
        });
    }
    function trimQueue() {
        const previews = queued.filter(job => job.kind === "preview");
        const thumbs = queued.filter(job => job.kind === "thumb")
            .sort((left, right) => left.priority - right.priority || left.sequence - right.sequence)
            .slice(0, 64);
        queued = previews.concat(thumbs);
    }
    function requestImage(item, kind, retry, priority) {
        if (!item || item.error) return;
        const key = item.key + ":" + kind;
        if (retry) {
            delete rendered[key];
            delete renderErrors[key];
            ++renderRevision;
        }
        if (rendered[key] || renderErrors[key] || inFlight[key]) return;
        const normalizedPriority = typeof priority === "number" && isFinite(priority)
            ? priority : kind === "preview" ? -1 : 100000;
        const existing = queued.find(job => job.key === key);
        if (existing) {
            if (normalizedPriority < existing.priority) {
                queued = queued.map(job => job.key === key
                    ? Object.assign({}, job, {priority: normalizedPriority}) : job);
                trimQueue();
                pump();
            }
            return;
        }
        const job = {
            key: key,
            item: item,
            kind: kind,
            priority: kind === "preview" ? -1 : normalizedPriority,
            sequence: nextJobSequence++
        };
        queued = [...queued, job];
        trimQueue();
        pump();
    }
    function pump() {
        while (activeRenders < 2 && queued.length) {
            let best = 0;
            for (let index = 1; index < queued.length; ++index) {
                const candidate = queued[index];
                const current = queued[best];
                if (candidate.priority < current.priority ||
                    candidate.priority === current.priority && candidate.sequence < current.sequence)
                    best = index;
            }
            const job = queued[best];
            queued = queued.slice(0, best).concat(queued.slice(best + 1));
            inFlight[job.key] = true;
            ++activeRenders;
            Backend.request("render", {path: job.item.path, key: job.item.key, kind: job.kind}, result => {
                delete inFlight[job.key];
                --activeRenders;
                if (result.ok) rendered[job.key] = result.url;
                else renderErrors[job.key] = result.error;
                ++renderRevision;
                Qt.callLater(pump);
            });
        }
    }
    function requestSelected() {
        if (selected) requestImage(selected, "preview", false, -1);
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
        target: Preferences
        function onReadyChanged() { if (Preferences.ready && Picker.shown) root.refresh(); }
    }
}
