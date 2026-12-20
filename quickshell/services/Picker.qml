pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root
    property bool mounted: false
    property bool shown: false
    property bool windowAlive: false
    property bool previewing: false
    property int previewReadyId: -1
    property string previewError: ""
    property int epoch: 0
    property int applyEpoch: -1
    property int completionId: -1
    property string toast: ""
    // Filled by the mounted FilmStrip with plain data only; no UI object is
    // retained by the service. This makes IPC diagnostics reflect Image.Ready.
    property var visibleThumbnailSnapshot: []
    // Plain UI data only; the service never keeps references to window objects.
    property var uiSnapshot: ({})
    readonly property bool canApply: shown && !previewing && Gallery.selectedId >= 0 && previewReadyId === Gallery.selectedId && !ApplyService.busy && !Gallery.loading && !Gallery.error

    function open() {
        if (shown)
            return;
        ++epoch;
        unmount.stop();
        autoClose.stop();
        mounted = true;
        shown = true;
        visibleThumbnailSnapshot = [];
        Gallery.refresh();
    }
    function close() {
        if (!mounted)
            return;
        ++epoch;
        shown = false;
        visibleThumbnailSnapshot = [];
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
            selectedPath: Gallery.selected?.path ?? "",
            libraryLoading: Gallery.loading,
            libraryError: Gallery.error,
            backendState: Backend.state,
            backendError: Backend.error,
            pendingRequestCount: Backend.pendingCount,
            count: Gallery.filtered.length,
            renderedThumbCount: Gallery.renderedThumbCount,
            queuedThumbCount: Gallery.queuedThumbCount,
            activeRenderCount: Gallery.activeRenders,
            visibleThumbs: visibleThumbnailSnapshot,
            visibleThumbCount: visibleThumbnailSnapshot.filter(item => item.inViewport).length,
            visibleThumbReadyCount: visibleThumbnailSnapshot.filter(item => item.inViewport && item.status === "ready").length,
            previewReadyId,
            previewing,
            canApply,
            paletteState: PalettePreview.state,
            palette: PalettePreview.colors,
            accentName: Preferences.accentName,
            accent: Theme.accent.toString(),
            previewError,
            busy: ApplyService.busy,
            completedId: ApplyService.completedId,
            pendingPath: ApplyService.pendingPath,
            completedPath: ApplyService.completedPath,
            applyError: ApplyService.error,
            configReady: Preferences.ready,
            configPath: Preferences.configPath,
            saveError: Preferences.saveError,
            ui: uiSnapshot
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
        function onFailed(message) {
            if (root.shown && root.epoch === root.applyEpoch) root.notify(message);
        }
        function onCompleted(imageId) {
            root.completionId = imageId;
            if (!root.shown || root.epoch !== root.applyEpoch)
                return;
            root.notify("壁纸和主题已应用");
            if (Gallery.selectedId === imageId)
                autoClose.restart();
        }
    }
}
