pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import qs.services

PanelWindow {
    id: window
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    // Ignore reserved panel areas without reserving any desktop space ourselves.
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "hypr-wallpaper-ui"
    WlrLayershell.keyboardFocus: Picker.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // These coordinates also drive the animation, keeping input on visible UI.
    mask: Region {
        PreviewRegion { index: 0 }
        PreviewRegion { index: 1 }
        PreviewRegion { index: 2 }
        Region {
            x: Math.floor(filmstrip.x)
            y: Math.floor(filmstrip.y)
            width: filmstrip.width
            height: Math.ceil(filmstrip.height)
            radius: filmstrip.cornerRadius
        }
        Region {
            x: Math.floor(settings.x)
            y: Math.floor(settings.y)
            width: settings.visible ? Math.ceil(settings.width) : 0
            height: settings.visible ? Math.ceil(settings.height) : 0
            radius: Theme.cardRadius
        }
        Region {
            x: Math.floor(details.x)
            y: Math.floor(details.y)
            width: details.visible ? Math.ceil(details.width) : 0
            height: details.visible ? Math.ceil(details.height) : 0
            radius: Theme.cardRadius
        }
    }
    component PreviewRegion: Region {
        required property int index
        readonly property var rect: preview.inputRegions[index]
        x: Math.floor(preview.x + (rect?.x ?? 0))
        y: Math.floor(preview.y + (rect?.y ?? 0))
        width: preview.visible ? Math.ceil(rect?.width ?? 0) : 0
        height: preview.visible ? Math.ceil(rect?.height ?? 0) : 0
        radius: Math.floor(rect?.radius ?? 0)
    }

    property real reveal: 0
    property bool settingsOpen: false
    property bool detailsOpen: false
    property Item detailsOrigin: null
    readonly property var errors: {
        const entries = [];
        if (ApplyService.error)
            entries.push({source: "apply", title: "应用失败", message: ApplyService.error, detail: ApplyService.diagnostic});
        if (Gallery.error)
            entries.push({source: "library", title: "图片库错误", message: Gallery.error});
        if (Picker.previewError && Picker.previewError !== Gallery.error)
            entries.push({source: "preview", title: "预览失败", message: Picker.previewError});
        if (Preferences.saveError)
            entries.push({source: "settings", title: Preferences.saveErrorStage === "read" ? "设置读取失败" : "设置保存失败",
                message: Preferences.saveError, detail: Preferences.saveErrorDetail, stage: Preferences.saveErrorStage});
        return entries;
    }
    onErrorsChanged: if (!errors.length && detailsOpen) Qt.callLater(() => {
        if (!window.errors.length && window.detailsOpen) window.closeDetails();
    })
    function openDetails(origin) {
        if (!errors.length) return;
        detailsOrigin = origin;
        settingsOpen = false;
        detailsOpen = true;
    }
    function closeDetails() {
        detailsOpen = false;
        if (detailsOrigin && detailsOrigin.visible && detailsOrigin.enabled)
            detailsOrigin.forceActiveFocus();
        else
            content.forceActiveFocus();
        detailsOrigin = null;
    }
    function itemRect(item) {
        const p = item.mapToItem(content, 0, 0);
        return {x: p.x, y: p.y, width: item.width, height: item.height};
    }
    function collectControls(item, controls) {
        if (!item.visible) return;
        if (item.objectName && item.width > 0 && item.height > 0)
            controls[item.objectName] = Object.assign(itemRect(item), {enabled: item.enabled});
        for (const child of item.children) collectControls(child, controls);
    }
    Binding {
        target: Picker
        property: "previewing"
        value: Picker.shown && preview.previewing
    }
    function applyFromKeyboard() {
        if (preview.previewing || filmstrip.hoverCandidateId >= 0) {
            filmstrip.cancelHoverPreview();
            return;
        }
        Picker.requestApply();
    }
    function publishSnapshot() {
        const controls = {};
        collectControls(content, controls);
        const focus = content.Window.window?.activeFocusItem;
        Picker.uiSnapshot = {
            width: content.width, height: content.height, settingsOpen, detailsOpen,
            focus: focus?.objectName ?? "", controls,
            settings: settings.scrollSnapshot(), errors,
            detailsText: details.fullText, copied: details.copied,
            detailsScroll: details.scrollSnapshot(),
            preview: preview.activeSlot ? Object.assign(itemRect(preview.activeSlot), {
                radius: preview.activeSlot.radius, borderWidth: preview.activeSlot.border.width,
                slots: preview.slotCount,
                hoverCandidateId: filmstrip.hoverCandidateId,
                hoverPreviewId: preview.hoverPreviewId,
                hoverPreviewKind: preview.hoverPreviewKind
            }) : null
        };
    }
    Timer {
        interval: 80
        running: Picker.shown
        repeat: true
        onTriggered: window.publishSnapshot()
    }
    Component.onDestruction: Picker.uiSnapshot = ({})
    Behavior on reveal {
        NumberAnimation {
            duration: Preferences.motionDuration
            easing.type: Easing.OutCubic
        }
    }
    Connections {
        target: Picker
        function onShownChanged() {
            window.reveal = Picker.shown ? 1 : 0;
        }
    }
    Component.onCompleted: {
        Qt.callLater(() => {
            window.reveal = Picker.shown ? 1 : 0;
            content.forceActiveFocus();
        });
    }

    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (window.detailsOpen) {
                    window.closeDetails();
                } else if (window.settingsOpen) {
                    window.settingsOpen = false;
                    filmstrip.focusSettings();
                } else
                    Picker.close();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F5) {
                if (!Gallery.loading) Gallery.refresh();
                event.accepted = true;
                return;
            }
            if (window.detailsOpen)
                return;
            if (settings.activeFocus || filmstrip.searchHasFocus)
                return;
            if (event.key === Qt.Key_Right)
                Gallery.move(1);
            else if (event.key === Qt.Key_Left)
                Gallery.move(-1);
            else if (event.key === Qt.Key_Home && !Gallery.empty)
                Gallery.select(Gallery.filtered[0].id);
            else if (event.key === Qt.Key_End && !Gallery.empty)
                Gallery.select(Gallery.filtered[Gallery.filtered.length - 1].id);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat) window.applyFromKeyboard();
            } else if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier))
                filmstrip.focusSearch();
            else
                return;
            event.accepted = true;
        }

        PreviewPane {
            id: preview
            enabled: !window.detailsOpen
            onDetailsRequested: origin => window.openDetails(origin)
            // Each decoded slot fits its own aspect ratio inside this area.
            width: Math.max(1, Math.min(content.width >= 1700 ? 1120 : 980, content.width - (content.width < 650 ? 32 : 120)))
            height: Math.max(1, filmstrip.restY - 80)
            x: (content.width - width) / 2
            y: (filmstrip.restY - height) / 2
            opacity: window.reveal
            visible: !Gallery.empty && window.reveal > 0
            MouseArea {
                anchors.fill: parent
                onPressed: mouse => { preview.forceActiveFocus(); mouse.accepted = false; }
            }
        }

        FilmStrip {
            id: filmstrip
            enabled: !window.detailsOpen
            readonly property real sideMargin: content.width < 650 ? 16 : 28
            readonly property real bottomMargin: 0
            readonly property real restY: content.height - height - bottomMargin
            x: sideMargin
            width: parent.width - sideMargin * 2
            y: restY + (1 - window.reveal) * height
            thumbnailHeight: content.height < 600 ? 96 : Preferences.thumbnailHeight
            settingsOpen: window.settingsOpen
            hasErrors: window.errors.length > 0
            errorMessage: window.errors[0]?.message ?? ""
            onSettingsRequested: window.settingsOpen = !window.settingsOpen
            onDetailsRequested: origin => window.openDetails(origin)
            onApplyRequested: window.applyFromKeyboard()
            onHoverCandidateIdChanged: preview.cancelStaleHover(hoverCandidateId)
            onHoverPreviewRequested: item => preview.showHoverPreview(item)
            onHoverPreviewCleared: preview.clearHoverPreview()
        }

        SettingsPanel {
            id: settings
            x: parent.width - width - (content.width < 650 ? 16 : 28)
            y: filmstrip.y - height - 12
            width: Math.min(294, parent.width - 32)
            height: Math.max(1, Math.min(implicitHeight, filmstrip.restY - 28))
            opacity: window.reveal
            visible: window.settingsOpen && window.reveal > 0
            onCloseRequested: {
                window.settingsOpen = false;
                filmstrip.focusSettings();
            }
        }
        ErrorDetailsPanel {
            id: details
            objectName: "detailsPanel"
            entries: window.errors
            width: Math.min(implicitWidth, parent.width - 56)
            height: Math.min(implicitHeight, filmstrip.restY - 32)
            x: (parent.width - width) / 2
            y: Math.max(16, (filmstrip.restY - height) / 2)
            opacity: window.reveal
            visible: window.detailsOpen && window.reveal > 0
            onCloseRequested: window.closeDetails()
        }
    }
}
