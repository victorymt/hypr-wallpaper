pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root
    property bool mounted: false
    property bool shown: false
    property bool windowAlive: false
    property int previewReadyId: -1
    property string previewError: ""
    property int epoch: 0
    property int applyEpoch: -1
    property int completionId: -1
    property string toast: ""
    readonly property bool canApply: shown && Gallery.selectedId >= 0 && previewReadyId === Gallery.selectedId && !ApplyService.busy

    function open() {
        if (shown)
            return;
        ++epoch;
        unmount.stop();
        autoClose.stop();
        mounted = true;
        shown = true;
    }
    function close() {
        if (!mounted)
            return;
        ++epoch;
        shown = false;
        autoClose.stop();
        Preferences.save();
        unmount.restart();
    }
    function toggle() {
        if (shown)
            close();
        else
            open();
    }
    function notify(message) {
        toast = message;
        toastTimeout.restart();
    }
    function requestApply() {
        if (!canApply)
            return;
        applyEpoch = epoch;
        ApplyService.requestApply(Gallery.selectedId);
    }
    function status() {
        return JSON.stringify({
            shown,
            mounted,
            windowAlive,
            selectedId: Gallery.selectedId,
            count: Gallery.filtered.length,
            previewReadyId,
            previewError,
            busy: ApplyService.busy,
            completedId: ApplyService.completedId,
            configReady: Preferences.ready,
            configPath: Preferences.configPath,
            saveError: Preferences.saveError
        });
    }

    Timer {
        id: unmount
        interval: Math.max(1, Preferences.motionDuration + 20)
        onTriggered: {
            if (!root.shown)
                root.mounted = false;
        }
    }
    Timer {
        id: toastTimeout
        interval: 2300
        onTriggered: root.toast = ""
    }
    Timer {
        id: autoClose
        interval: 350
        onTriggered: {
            if (root.shown && root.epoch === root.applyEpoch && Gallery.selectedId === root.completionId)
                root.close();
        }
    }
    Connections {
        target: ApplyService
        function onCompleted(imageId) {
            root.completionId = imageId;
            if (!root.shown || root.epoch !== root.applyEpoch)
                return;
            root.notify("演示完成");
            if (Gallery.selectedId === imageId)
                autoClose.restart();
        }
    }
}
