import QtQuick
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
        Region {
            x: Math.floor(preview.x + (preview.width - preview.inputWidth) / 2)
            y: Math.floor(preview.y + (preview.height - preview.inputHeight) / 2)
            width: preview.visible ? Math.ceil(preview.inputWidth) : 0
            height: preview.visible ? Math.ceil(preview.inputHeight) : 0
        }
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
    }

    property real reveal: 0
    property bool settingsOpen: false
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
                if (window.settingsOpen) {
                    window.settingsOpen = false;
                    filmstrip.focusSettings();
                } else
                    Picker.close();
                event.accepted = true;
                return;
            }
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
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                Picker.requestApply();
            else if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier))
                filmstrip.focusSearch();
            else
                return;
            event.accepted = true;
        }

        PreviewPane {
            id: preview
            readonly property real maxImageWidth: Math.max(1, Math.min(content.width >= 1700 ? 1120 : 980, content.width - (content.width < 650 ? 32 : 120)))
            readonly property real maxImageHeight: Math.max(1, filmstrip.restY - 80)
            readonly property real ratio: Gallery.selected ? Gallery.selected.width / Gallery.selected.height : 16 / 9
            width: Math.min(maxImageWidth, maxImageHeight * ratio)
            height: width / ratio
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
            readonly property real sideMargin: content.width < 650 ? 16 : 28
            readonly property real bottomMargin: 0
            readonly property real restY: content.height - height - bottomMargin
            x: sideMargin
            width: parent.width - sideMargin * 2
            y: restY + (1 - window.reveal) * height
            thumbnailHeight: content.height < 600 ? 96 : Preferences.thumbnailHeight
            settingsOpen: window.settingsOpen
            onSettingsRequested: window.settingsOpen = !window.settingsOpen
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
    }
}
