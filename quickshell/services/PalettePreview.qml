pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Preview only the settled selection. Hovering never runs a command and an
// apply wrapper cannot accidentally be invoked as a preview provider.
Singleton {
    id: root
    readonly property string executable: Quickshell.env("HYPR_WALLPAPER_PREVIEW_MATUGEN")
        || (Quickshell.env("HYPR_WALLPAPER_MATUGEN") ? "" : "matugen")
    readonly property string wanted: Picker.shown && !Gallery.loading && !Gallery.error && Gallery.selected
        && !Gallery.selected.error && Picker.previewReadyId === Gallery.selectedId ? Gallery.selected.key : ""
    property string state: "idle"
    property var colors: []
    // Keep the last accent while decoding a new image and during the debounce.
    property string primary: ""
    property var cache: []
    property string activeKey: ""
    property int revision: 0
    property int activeRevision: -1

    function schedule() {
        ++revision;
        settle.stop();
        if (reader.running) reader.running = false;
        const cached = cache.find(entry => entry.key === wanted);
        colors = cached?.colors ?? [];
        state = !wanted ? "idle" : cached ? "ready" : executable ? "loading" : "unavailable";
        if (cached || state === "unavailable") primary = colors[0] ?? "";
        if (state === "loading") settle.restart();
    }
    function start() {
        if (state !== "loading" || !wanted || activeKey || settle.running) return;
        activeKey = wanted;
        activeRevision = revision;
        // Use the original path and the same Matugen config as apply. The dry
        // run skips wallpaper, templates and hooks. Bound a stalled decoder.
        reader.command = ["timeout", "-k", "1s", "8s", executable, "--dry-run", "-j", "hex", "image", Gallery.selected.path];
        reader.running = true;
    }
    function parseColors(output) {
        try {
            const data = JSON.parse(output).colors;
            const roles = ["primary", "secondary", "tertiary", "surface_container_low", "on_surface"];
            const swatches = roles.map(role => data[role].default.color);
            if (swatches.every(value => typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value)))
                return swatches;
        } catch (_) { /* A missing palette must never disable Apply. */ }
        return [];
    }
    function finish(exitCode, output) {
        if (activeRevision === revision && activeKey === wanted) {
            colors = exitCode === 0 ? parseColors(output) : [];
            primary = colors[0] ?? "";
            if (primary) cache = [{key: wanted, colors}, ...cache.slice(0, 31)];
            state = primary ? "ready" : "unavailable";
        }
        activeKey = "";
        Qt.callLater(start);
    }
    onWantedChanged: schedule()
    Connections {
        target: Gallery
        function onLoadingChanged() { if (Gallery.loading) root.cache = []; }
    }
    Timer {
        id: settle
        interval: 160
        onTriggered: root.start()
    }
    Process {
        id: reader
        stdout: StdioCollector { id: output }
        // QProcess::ExitStatus is absent from the installed type metadata.
        // qmllint disable signal-handler-parameters
        onExited: function(exitCode) { root.finish(exitCode, output.text); }
        // qmllint enable signal-handler-parameters
    }
}
