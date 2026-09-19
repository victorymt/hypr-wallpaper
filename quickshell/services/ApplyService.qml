pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root
    readonly property bool busy: pendingId >= 0
    property int pendingId: -1
    property int completedId: -1
    property string pendingPath: ""
    property string completedPath: ""
    property string error: ""
    property string diagnostic: ""
    property var result: null
    signal completed(int imageId)
    signal failed(string message)

    function requestApply(imageId) {
        const item = Gallery.images.find(item => item.id === imageId);
        if (busy || !item) return false;
        pendingId = imageId;
        pendingPath = item.path;
        error = "";
        diagnostic = "";
        result = null;
        operation.command = [Backend.python, "-u", Backend.script, "apply", pendingPath];
        operation.running = true;
        watchdog.restart();
        startup.restart();
        return true;
    }
    function finish(success, message) {
        if (pendingId < 0) return;
        watchdog.stop();
        startup.stop();
        const id = pendingId;
        const path = pendingPath;
        pendingId = -1;
        pendingPath = "";
        if (success) {
            completedId = id;
            completedPath = path;
            completed(id);
        } else {
            error = message || "应用失败，请重试";
            failed(error);
        }
    }
    Process {
        id: operation
        onStarted: startup.stop()
        stdout: SplitParser {
            onRead: data => {
                try { root.result = JSON.parse(data); }
                catch (_) { root.diagnostic = (root.diagnostic + "\n" + data).slice(-8192); }
            }
        }
        stderr: SplitParser { onRead: data => root.diagnostic = (root.diagnostic + "\n" + data).slice(-8192) }
        // QProcess::ExitStatus is absent from the installed type metadata.
        // qmllint disable signal-handler-parameters
        onExited: function(exitCode) {
            if (root.result?.diagnostic) root.diagnostic = root.result.diagnostic;
            root.finish(exitCode === 0 && root.result?.ok === true,
                        root.result?.error || "无法运行壁纸后端，请检查依赖或日志");
        }
        // qmllint enable signal-handler-parameters
    }
    Timer {
        id: startup
        interval: 3000
        onTriggered: {
            root.finish(false, "无法启动壁纸后端，请运行 launch.sh 检查依赖");
            operation.running = false;
        }
    }
    Timer {
        id: watchdog
        interval: 130000
        onTriggered: {
            operation.running = false;
            root.finish(false, "壁纸后端无响应，部分主题可能已更新");
        }
    }
}
