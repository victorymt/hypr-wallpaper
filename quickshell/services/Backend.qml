pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "RequestState.js" as Requests

Singleton {
    id: root
    readonly property string python: Quickshell.env("HYPR_WALLPAPER_PYTHON") || Quickshell.shellPath("../.venv/bin/python")
    readonly property string script: Quickshell.shellPath("../backend/wallpaper.py")
    readonly property bool ready: state === "ready"
    property string state: "idle"
    property string error: ""
    property int pendingCount: 0
    property string diagnostic: ""
    property var session: null
    property var tracker: Requests.create({
        now: () => Date.now(),
        changed: () => root.publish(),
        start: epoch => root.startSession(epoch),
        send: (epoch, request) => {
            if (root.session && root.session.epoch === epoch)
                root.session.write(JSON.stringify(request) + "\n");
        },
        stop: epoch => root.stopSession(epoch, 15),
        kill: epoch => root.stopSession(epoch, 9),
        callbackError: error => console.warn("Wallpaper response callback:", error)
    })

    function publish() {
        state = tracker.state;
        error = tracker.error;
        pendingCount = tracker.count();
    }
    function request(operation, payload, callback, options) {
        return tracker.request(operation, payload, callback, options);
    }
    function startSession(epoch) {
        diagnostic = "";
        session = workerComponent.createObject(root, {epoch: epoch});
        session.running = true;
    }
    function stopSession(epoch, signal) {
        if (!session || session.epoch !== epoch) return;
        if (session.running) session.signal(signal);
        else ended(session);
    }
    function ended(worker) {
        if (session !== worker) return;
        session = null;
        const epoch = worker.epoch;
        Qt.callLater(() => worker.destroy());
        tracker.exited(epoch, "图片后端已停止，请刷新重试" + (diagnostic ? "：" + diagnostic : ""));
    }
    Component {
        id: workerComponent
        Process {
            id: worker
            required property int epoch
            command: [root.python, "-u", root.script, "serve"]
            stdinEnabled: true
            stdout: SplitParser { onRead: data => root.tracker.receive(worker.epoch, data) }
            stderr: SplitParser {
                onRead: data => {
                    if (root.session === worker)
                        root.diagnostic = (root.diagnostic + "\n" + data).slice(-2000);
                }
            }
            // Installed Quickshell metadata omits QProcess::ExitStatus. Native
            // recovery tests exercise this signal; we do not use that enum.
            // qmllint disable signal-handler-parameters
            onExited: function(exitCode) { root.ended(worker); }
            // qmllint enable signal-handler-parameters
        }
    }
    Timer {
        interval: 100
        repeat: true
        running: root.state === "starting" || root.state === "ready" && root.pendingCount > 0 || root.state === "stopping"
        onTriggered: root.tracker.tick()
    }
}
