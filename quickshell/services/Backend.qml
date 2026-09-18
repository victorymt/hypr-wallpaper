pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property string python: Quickshell.env("HYPR_WALLPAPER_PYTHON") || Quickshell.shellPath("../.venv/bin/python")
    readonly property string script: Quickshell.shellPath("../backend/wallpaper.py")
    property bool ready: false
    property int sequence: 0
    property var callbacks: ({})
    property var waiting: []
    property string diagnostic: ""

    function request(operation, payload, callback) {
        const id = ++sequence;
        callbacks[id] = callback;
        const request = Object.assign({id: id, op: operation}, payload);
        if (ready) {
            process.write(JSON.stringify(request) + "\n");
        } else {
            waiting.push(request);
            if (!process.running) {
                diagnostic = "";
                process.running = true;
            }
            startup.restart();
        }
    }
    function fail(message) {
        ready = false;
        waiting = [];
        const pending = callbacks;
        callbacks = ({});
        for (const key of Object.keys(pending))
            pending[key]({ok: false, error: message});
    }
    function receive(line) {
        try {
            const result = JSON.parse(line);
            if (result.ready) {
                ready = true;
                startup.stop();
                for (const request of waiting)
                    process.write(JSON.stringify(request) + "\n");
                waiting = [];
            } else if (callbacks[result.id]) {
                const callback = callbacks[result.id];
                delete callbacks[result.id];
                callback(result);
            }
        } catch (error) {
            console.warn("Wallpaper backend response:", error);
        }
    }
    Process {
        id: process
        command: [root.python, "-u", root.script, "serve"]
        stdinEnabled: true
        stdout: SplitParser { onRead: data => root.receive(data) }
        stderr: SplitParser { onRead: data => root.diagnostic = (root.diagnostic + "\n" + data).slice(-2000) }
        onExited: function(exitCode, exitStatus) {
            startup.stop();
            root.fail("图片后端已停止，请刷新重试" + (root.diagnostic ? "：" + root.diagnostic : ""));
        }
    }
    Timer {
        id: startup
        interval: 10000
        onTriggered: {
            root.fail("无法启动图片后端，请运行 launch.sh 安装依赖");
            process.running = false;
        }
    }
}
