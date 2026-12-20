pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../data/Wallpapers.js" as Legacy

Singleton {
    id: root

    property bool ready: false
    property bool animations: true
    property int thumbnailHeight: 144
    property int thumbnailSpacing: 10
    property int visibleCount: 7
    property real centerScale: 1.22
    property real inertia: 0.85
    property real snapStrength: 0.75
    property bool infiniteLoop: true
    property real dragSensitivity: 1.0
    property bool previewBorder: true
    property int previewRadius: 16
    property int previewBorderWidth: 1
    property int duration: 220
    property string accentName: "mint"
    property var favorites: []
    property string selectedPath: ""
    property string saveError: ""
    property string saveErrorStage: ""
    property string saveErrorDetail: ""
    property bool retryingSave: false
    readonly property string configPath: Quickshell.env("HYPR_WALLPAPER_CONFIG") || ((Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/hypr-wallpaper/ui.json")
    // Kept as a public compatibility property for older components and IPC users.
    readonly property color accent: accentName === "ice" ? "#c0dfee" : accentName === "rose" ? "#f3cebf" : "#bee3d2"
    readonly property int motionDuration: animations ? duration : 0

    function clamp(value, low, high, fallback) {
        return typeof value === "number" && isFinite(value) ? Math.round(Math.max(low, Math.min(high, value))) : fallback;
    }

    function clampReal(value, low, high, fallback, digits) {
        if (typeof value !== "number" || !isFinite(value))
            return fallback;
        const factor = Math.pow(10, digits || 2);
        return Math.round(Math.max(low, Math.min(high, value)) * factor) / factor;
    }

    function normalizeVisibleCount(value) {
        const count = clamp(value, 3, 11, 7);
        return count % 2 === 0 ? count - 1 : count;
    }

    function restore(text) {
        try {
            const state = JSON.parse(text);
            if (!state || typeof state !== "object" || Array.isArray(state))
                throw new Error("Invalid settings object");
            animations = typeof state.animations === "boolean" ? state.animations : true;
            thumbnailHeight = clamp(state.thumbnailHeight, 96, 192, 144);
            thumbnailSpacing = clamp(state.thumbnailSpacing, 4, 32, 10);
            visibleCount = normalizeVisibleCount(state.visibleCount);
            centerScale = clampReal(state.centerScale, 1, 1.5, 1.22, 2);
            inertia = clampReal(state.inertia, 0, 1.5, 0.85, 2);
            snapStrength = clampReal(state.snapStrength, 0.1, 1, 0.75, 2);
            infiniteLoop = typeof state.infiniteLoop === "boolean" ? state.infiniteLoop : true;
            dragSensitivity = clampReal(state.dragSensitivity, 0.5, 2, 1, 2);
            previewBorder = typeof state.previewBorder === "boolean" ? state.previewBorder : true;
            previewRadius = clamp(state.previewRadius, 0, 32, 16);
            previewBorderWidth = clamp(state.previewBorderWidth, 0, 4, 1);
            duration = clamp(state.duration, 100, 500, 220);
            accentName = ["mint", "ice", "rose", "wallpaper"].includes(state.accentName) ? state.accentName : "mint";
            const directory = (Quickshell.env("HYPR_WALLPAPER_DIR") || "/data/Wallpapers").replace(/\/$/, "");
            const legacyPath = id => Number.isInteger(id) && Legacy.entries[id] ? directory + "/" + Legacy.entries[id].name : "";
            favorites = Array.isArray(state.favorites) ? [...new Set(state.favorites.map(value => typeof value === "string" ? value : legacyPath(value)).filter(value => value.startsWith("/")))] : [];
            selectedPath = typeof state.selectedPath === "string" && state.selectedPath.startsWith("/") ? state.selectedPath : legacyPath(state.selectedId ?? 2);
        } catch (error) {
            console.warn("Wallpaper settings: using defaults:", error.message);
        }
        ready = true;
    }

    function scheduleSave() {
        if (ready)
            saveTimer.restart();
    }
    function save() {
        if (!ready || retryingSave || saveErrorStage === "read")
            return;
        saveTimer.stop();
        if (saveErrorStage === "write") {
            // FileView caches even a failed write. Reload its baseline before
            // submitting the same content again so setText cannot skip it.
            retryingSave = true;
            settingsFile.reload();
            return;
        }
        settingsFile.setText(serialized());
    }
    function serialized() {
        return JSON.stringify({
            version: 2,
            animations,
            thumbnailHeight,
            thumbnailSpacing,
            visibleCount,
            centerScale,
            inertia,
            snapStrength,
            infiniteLoop,
            dragSensitivity,
            previewBorder,
            previewRadius,
            previewBorderWidth,
            duration,
            accentName,
            favorites,
            selectedPath
        }, null, 2);
    }
    function clearSaveError() {
        saveError = "";
        saveErrorStage = "";
        saveErrorDetail = "";
    }
    function finishSaveRetry(loaded) {
        retryingSave = false;
        const desired = serialized();
        if (loaded && settingsFile.text() === desired)
            clearSaveError();
        else
            settingsFile.setText(desired);
    }
    function resetAppearance() {
        animations = true;
        thumbnailHeight = 144;
        thumbnailSpacing = 10;
        visibleCount = 7;
        centerScale = 1.22;
        inertia = 0.85;
        snapStrength = 0.75;
        infiniteLoop = true;
        dragSensitivity = 1;
        previewBorder = true;
        previewRadius = 16;
        previewBorderWidth = 1;
        duration = 220;
        accentName = "mint";
    }
    function toggleFavorite(id) {
        favorites = favorites.includes(id) ? favorites.filter(value => value !== id) : [...favorites, id];
    }

    onAnimationsChanged: scheduleSave()
    onThumbnailHeightChanged: scheduleSave()
    onThumbnailSpacingChanged: scheduleSave()
    onVisibleCountChanged: scheduleSave()
    onCenterScaleChanged: scheduleSave()
    onInertiaChanged: scheduleSave()
    onSnapStrengthChanged: scheduleSave()
    onInfiniteLoopChanged: scheduleSave()
    onDragSensitivityChanged: scheduleSave()
    onPreviewBorderChanged: scheduleSave()
    onPreviewRadiusChanged: scheduleSave()
    onPreviewBorderWidthChanged: scheduleSave()
    onDurationChanged: scheduleSave()
    onAccentNameChanged: scheduleSave()
    onFavoritesChanged: scheduleSave()
    onSelectedPathChanged: scheduleSave()

    FileView {
        id: settingsFile
        path: root.configPath
        preload: true
        printErrors: false
        atomicWrites: true
        onLoaded: {
            if (root.retryingSave)
                Qt.callLater(() => root.finishSaveRetry(true));
            else if (!root.ready)
                root.restore(text());
        }
        onLoadFailed: error => {
            if (root.retryingSave) {
                Qt.callLater(() => root.finishSaveRetry(false));
                return;
            }
            if (!root.ready)
                root.ready = true;
            if (error !== FileViewError.FileNotFound) {
                root.saveErrorStage = "read";
                root.saveErrorDetail = FileViewError.toString(error) + "\n" + root.configPath
                    + "\n本次会话暂停保存设置。修复文件后，请重启壁纸选择器。";
                root.saveError = "无法读取设置";
            }
        }
        onSaved: root.clearSaveError()
        onSaveFailed: error => {
            root.saveErrorStage = "write";
            root.saveErrorDetail = FileViewError.toString(error) + "\n" + root.configPath;
            root.saveError = "设置保存失败";
            console.warn("Wallpaper settings write failed:", FileViewError.toString(error));
        }
    }
    Timer {
        id: saveTimer
        interval: 250
        onTriggered: root.save()
    }
}
