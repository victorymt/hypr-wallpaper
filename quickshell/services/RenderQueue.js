.pragma library

function keyFor(item, kind) { return item.key + ":" + kind; }

// Each instance owns plain data only. QML publishes snapshots and performs I/O.
function create() {
    const queue = {
        maxConcurrent: 2, maxQueuedThumbs: 64, generation: 0, sequence: 0,
        rendered: {}, errors: {}, demands: {}, inFlight: {}, queued: [], paused: false
    };
    queue.activeCount = function() { return Object.keys(queue.inFlight).length; };
    queue.rebuild = function() {
        const jobs = [];
        for (const key of Object.keys(queue.demands)) {
            if (queue.rendered[key] || queue.errors[key] || queue.inFlight[key]) continue;
            jobs.push(Object.assign({key: key, generation: queue.generation}, queue.demands[key]));
        }
        jobs.sort((a, b) => a.priority - b.priority || a.sequence - b.sequence);
        const previews = jobs.filter(job => job.kind === "preview");
        queue.queued = queue.paused ? [] : previews.concat(jobs.filter(job => job.kind === "thumb").slice(0, queue.maxQueuedThumbs));
    };
    queue.reset = function() {
        ++queue.generation;
        queue.demands = {};
        queue.queued = [];
        queue.rendered = {};
        queue.errors = {};
        // An older generation keeps its slots/keys until its callbacks settle.
    };
    queue.pause = function() {
        if (queue.paused) return;
        queue.paused = true;
        ++queue.generation;
        queue.demands = {};
        queue.queued = [];
    };
    queue.resume = function() {
        queue.paused = false;
        queue.rebuild();
    };
    queue.request = function(item, kind, retry, priority) {
        const key = item && !item.error ? keyFor(item, kind) : null;
        if (kind === "preview") {
            // A broken or empty selection still replaces the previous demand.
            // Leave active jobs alone; their completion owns releasing slots.
            for (const other of Object.keys(queue.demands)) {
                if (queue.demands[other].kind === "preview" && other !== key)
                    delete queue.demands[other];
            }
        }
        if (key === null) {
            if (kind === "preview") queue.rebuild();
            return;
        }
        if (retry) {
            delete queue.rendered[key];
            delete queue.errors[key];
        }
        if (!queue.rendered[key] && !queue.errors[key]) {
            const previous = queue.demands[key];
            queue.demands[key] = {
                item: item, kind: kind,
                priority: kind === "preview" ? -1 : Math.max(0, typeof priority === "number" && isFinite(priority) ? priority : 100000),
                sequence: previous ? previous.sequence : queue.sequence++
            };
        }
        queue.rebuild();
    };
    queue.updateThumbnails = function(entries) {
        const previous = queue.demands;
        const demands = {};
        for (const key of Object.keys(previous)) {
            if (previous[key].kind === "preview") demands[key] = previous[key];
        }
        for (const entry of entries || []) {
            if (!entry || !entry.item || entry.item.error) continue;
            const key = keyFor(entry.item, "thumb");
            if (queue.rendered[key] || queue.errors[key]) continue;
            const priority = Math.max(0, typeof entry.priority === "number" && isFinite(entry.priority) ? entry.priority : 100000);
            if (demands[key] && demands[key].priority <= priority) continue;
            demands[key] = {
                item: entry.item, kind: "thumb", priority: priority,
                sequence: previous[key] ? previous[key].sequence : queue.sequence++
            };
        }
        queue.demands = demands;
        queue.rebuild();
    };
    queue.take = function() {
        if (queue.paused || queue.activeCount() >= queue.maxConcurrent || !queue.queued.length) return null;
        const job = queue.queued.shift();
        queue.inFlight[job.key] = job;
        return job;
    };
    queue.complete = function(job, result) {
        if (queue.inFlight[job.key] !== job) return;
        delete queue.inFlight[job.key];
        if (job.generation === queue.generation) {
            if (result.ok) queue.rendered[job.key] = result.url;
            else queue.errors[job.key] = result.error;
        }
        queue.rebuild();
    };
    return queue;
}
