pragma Singleton
import QtQuick
import Quickshell
import qs.services
import "RenderQueue.js" as Queue

Singleton {
    id: root
    property var scheduler: Queue.create()
    property int revision: 0
    readonly property int maxConcurrent: scheduler.maxConcurrent
    readonly property int maxQueuedThumbs: scheduler.maxQueuedThumbs
    readonly property var rendered: { const r = revision; return scheduler.rendered; }
    readonly property var renderErrors: { const r = revision; return scheduler.errors; }
    readonly property var queued: { const r = revision; return scheduler.queued.slice(); }
    readonly property var inFlight: { const r = revision; return Object.assign({}, scheduler.inFlight); }
    readonly property int activeRenders: { const r = revision; return scheduler.activeCount(); }

    function imageUrl(item, kind) {
        const r = revision;
        return scheduler.rendered[Queue.keyFor(item, kind)] || "";
    }
    function imageError(item, kind) {
        const r = revision;
        return item.error || scheduler.errors[Queue.keyFor(item, kind)] || "";
    }
    function reset() {
        scheduler.reset();
        ++revision;
    }
    function requestImage(item, kind, retry, priority) {
        scheduler.request(item, kind, retry, priority);
        ++revision;
        pump();
    }
    function updateThumbnailDemand(items) {
        scheduler.updateThumbnails(items);
        ++revision;
        pump();
    }
    function pump() {
        if (!Backend.ready || Gallery.loading) return;
        let job;
        while ((job = scheduler.take()) !== null) {
            const current = job;
            ++revision;
            Backend.request("render", {path: current.item.path, key: current.item.key, kind: current.kind}, result => {
                root.scheduler.complete(current, result);
                ++root.revision;
                Qt.callLater(root.pump);
            });
        }
    }
    Connections {
        target: Gallery
        function onLoadingChanged() { if (!Gallery.loading) Qt.callLater(root.pump); }
    }
    Connections {
        target: Backend
        function onStateChanged() {
            if (Backend.state === "stopping" || Backend.state === "failed") root.scheduler.pause();
            else if (Backend.ready) root.scheduler.resume();
            ++root.revision;
            Qt.callLater(root.pump);
        }
    }
}
