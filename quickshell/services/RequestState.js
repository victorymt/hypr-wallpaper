.pragma library

// The QML adapter owns processes and the clock. Tests drive this same lifecycle.
function create(hooks) {
    const client = {
        state: "idle", error: "", epoch: 0, sequence: 0,
        pending: {}, recovery: [], alive: false,
        startupDeadline: 0, stopDeadline: 0, killed: false
    };
    function changed() { hooks.changed(); }
    function validItem(item) {
        return item && typeof item === "object" && typeof item.path === "string" && item.path.startsWith("/")
            && typeof item.name === "string" && typeof item.key === "string" && item.key.length > 0
            && Number.isInteger(item.width) && item.width > 0 && Number.isInteger(item.height) && item.height > 0
            && typeof item.error === "string";
    }
    function complete(entry, result) {
        try { entry.callback(result); }
        catch (error) { if (hooks.callbackError) hooks.callbackError(error); }
    }
    function send(entry) {
        entry.deadline = hooks.now() + (entry.request.op === "scan" ? 120000 : 30000);
        hooks.send(client.epoch, entry.request);
    }
    function start(entries) {
        ++client.epoch;
        client.state = "starting";
        client.error = "";
        client.alive = true;
        client.killed = false;
        client.startupDeadline = hooks.now() + 10000;
        for (const entry of entries) client.pending[entry.request.id] = entry;
        changed();
        hooks.start(client.epoch);
    }
    client.count = function() {
        return Object.keys(client.pending).length + client.recovery.length;
    };
    client.request = function(operation, payload, callback, options) {
        const id = ++client.sequence;
        const entry = {request: Object.assign({}, payload, {id: id, op: operation}), callback: callback, deadline: 0};
        if (client.state === "failed" || client.state === "stopping") {
            if (!options || !options.recover) {
                complete(entry, {ok: false, error: client.error, fatal: true});
            } else if (client.state === "stopping") {
                client.recovery.push(entry);
                changed();
            } else start([entry]);
        } else if (client.state === "idle") {
            start([entry]);
        } else {
            client.pending[id] = entry;
            changed();
            if (client.state === "ready") send(entry);
        }
        return id;
    };
    client.fail = function(message) {
        if (client.state === "failed" || client.state === "stopping") return;
        const epoch = client.epoch;
        const entries = Object.values(client.pending);
        client.pending = {};
        client.error = message;
        client.state = client.alive ? "stopping" : "failed";
        client.stopDeadline = hooks.now() + 2000;
        changed();
        for (const entry of entries) complete(entry, {ok: false, error: message, fatal: true});
        if (client.alive && client.epoch === epoch) hooks.stop(epoch);
    };
    client.exited = function(epoch, message) {
        if (epoch !== client.epoch) return;
        client.alive = false;
        if (client.state !== "stopping" && client.state !== "failed")
            client.fail(message || "图片后端已停止，请刷新重试");
        if (epoch !== client.epoch) return;
        client.state = "failed";
        changed();
        if (client.recovery.length) {
            const entries = client.recovery;
            client.recovery = [];
            start(entries);
        }
    };
    client.receive = function(epoch, line) {
        if (epoch !== client.epoch || (client.state !== "starting" && client.state !== "ready")) return;
        let result;
        try { result = JSON.parse(line); }
        catch (_) { client.fail("图片后端响应无效，请刷新重试"); return; }
        if (!result || typeof result !== "object" || Array.isArray(result)) {
            client.fail("图片后端响应无效，请刷新重试");
            return;
        }
        if (result.ready === true) {
            if (client.state !== "starting") return;
            client.state = "ready";
            changed();
            for (const entry of Object.values(client.pending)) send(entry);
            return;
        }
        if (!Number.isInteger(result.id)) {
            client.fail("图片后端响应缺少请求标识，请刷新重试");
            return;
        }
        const entry = client.pending[result.id];
        if (!entry) return;
        const valid = typeof result.ok === "boolean" && (result.ok
            ? entry.request.op === "scan" ? Array.isArray(result.items) && result.items.every(validItem) : typeof result.url === "string" && result.url.length > 0
            : typeof result.error === "string" && result.error.length > 0);
        if (client.state !== "ready" || !valid) {
            client.fail("图片后端响应缺少必要字段，请刷新重试");
            return;
        }
        delete client.pending[result.id];
        changed();
        complete(entry, result);
    };
    client.tick = function() {
        const now = hooks.now();
        if (client.state === "starting" && now >= client.startupDeadline) {
            client.fail("无法启动图片后端，请运行 launch.sh 检查依赖");
        } else if (client.state === "ready") {
            for (const entry of Object.values(client.pending)) {
                if (entry.deadline && now >= entry.deadline) {
                    client.fail(entry.request.op === "scan" ? "读取图片库超时，请刷新重试" : "生成图片预览超时，请刷新重试");
                    break;
                }
            }
        } else if (client.state === "stopping" && !client.killed && now >= client.stopDeadline) {
            client.killed = true;
            hooks.kill(client.epoch);
        }
    };
    return client;
}
