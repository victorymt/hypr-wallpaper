pragma Singleton
import QtQuick
import Quickshell
import qs.services

// Owns the asynchronous image-render queue. UI components submit a snapshot
// of their current demand; work that falls outside that snapshot is discarded
// before it can starve the visible thumbnails.
Singleton {
    id: root

    readonly property int maxConcurrent: 2
    readonly property int maxQueuedThumbs: 64
    property var rendered: ({})
    property var renderErrors: ({})
    property var queued: []
    property var inFlight: ({})
    property var demands: ({})
    property int activeRenders: 0
    property int revision: 0
    property int generation: 0
    property int nextSequence: 0

    function keyFor(item, kind) {
        return item.key + ":" + kind;
    }

    function imageUrl(item, kind) {
        const revision = root.revision;
        return root.rendered[keyFor(item, kind)] || "";
    }

    function imageError(item, kind) {
        const revision = root.revision;
        return root.renderErrors[keyFor(item, kind)] || "";
    }

    function reset() {
        ++generation;
        demands = ({});
        queued = [];
        // Active backend requests cannot be cancelled. Keep their keys marked
        // so a new generation waits for the old request instead of rendering
        // the same image twice; its completion will rebuild the new queue.
        rendered = ({});
        renderErrors = ({});
        ++revision;
        pump();
    }

    function requestImage(item, kind, retry, priority) {
        if (!item || item.error) return;
        const key = keyFor(item, kind);
        if (retry) {
            const nextRendered = Object.assign({}, rendered);
            const nextErrors = Object.assign({}, renderErrors);
            delete nextRendered[key];
            delete nextErrors[key];
            rendered = nextRendered;
            renderErrors = nextErrors;
            ++revision;
        }
        if (rendered[key] || renderErrors[key]) return;

        const normalizedPriority = typeof priority === "number" && isFinite(priority)
            ? priority : kind === "preview" ? -1 : 100000;
        const nextDemands = Object.assign({}, demands);
        if (kind === "preview") {
            // There is only one useful preview. Drop older selections so a
            // rapid keyboard scan cannot turn previews into an unbounded queue.
            for (const demandKey of Object.keys(nextDemands)) {
                if (nextDemands[demandKey].kind === "preview" && demandKey !== key)
                    delete nextDemands[demandKey];
            }
        }
        const previous = nextDemands[key];
        nextDemands[key] = {
            item: item,
            kind: kind,
            priority: Math.min(kind === "preview" ? -1 : normalizedPriority,
                               previous?.priority ?? normalizedPriority),
            sequence: previous?.sequence ?? nextSequence++
        };
        demands = nextDemands;
        if (inFlight[key]) return;
        rebuildQueue();
    }

    // Replace the thumbnail demand set in one operation. This prevents a
    // fast drag from leaving every old viewport in the queue.
    function updateThumbnailDemand(items) {
        const nextDemands = {};
        for (const demand of Object.values(demands)) {
            if (demand.kind === "preview")
                nextDemands[keyFor(demand.item, demand.kind)] = demand;
        }
        for (const entry of items || []) {
            if (!entry || !entry.item || entry.item.error) continue;
            const key = keyFor(entry.item, "thumb");
            if (rendered[key] || renderErrors[key]) continue;
            const previous = demands[key];
            nextDemands[key] = {
                item: entry.item,
                kind: "thumb",
                priority: entry.priority,
                sequence: previous?.sequence ?? nextSequence++
            };
        }
        demands = nextDemands;
        rebuildQueue();
    }

    function rebuildQueue() {
        const previews = [];
        const thumbs = [];
        for (const key of Object.keys(demands)) {
            const demand = demands[key];
            if (rendered[key] || renderErrors[key] || inFlight[key]) continue;
            const job = Object.assign({key: key, generation: generation}, demand);
            if (job.kind === "preview") previews.push(job);
            else thumbs.push(job);
        }
        thumbs.sort((left, right) => left.priority - right.priority || left.sequence - right.sequence);
        queued = previews.concat(thumbs.slice(0, maxQueuedThumbs));
        pump();
    }

    function pump() {
        while (activeRenders < maxConcurrent && queued.length) {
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
            const nextInFlight = Object.assign({}, inFlight);
            nextInFlight[job.key] = true;
            inFlight = nextInFlight;
            ++activeRenders;
            Backend.request("render", {path: job.item.path, key: job.item.key, kind: job.kind}, result => {
                const remaining = Object.assign({}, root.inFlight);
                delete remaining[job.key];
                root.inFlight = remaining;
                root.activeRenders = Math.max(0, root.activeRenders - 1);

                // A scan/reopen invalidates the old result. It still releases
                // its slot, but cannot overwrite the new library state.
                if (job.generation === root.generation) {
                    if (result.ok) {
                        const nextRendered = Object.assign({}, root.rendered);
                        nextRendered[job.key] = result.url;
                        root.rendered = nextRendered;
                    } else {
                        const nextErrors = Object.assign({}, root.renderErrors);
                        nextErrors[job.key] = result.error;
                        root.renderErrors = nextErrors;
                    }
                    ++root.revision;
                }
                Qt.callLater(root.rebuildQueue);
            });
        }
    }
}
