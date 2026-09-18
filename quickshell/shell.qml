//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma ShellId hypr-wallpaper-ui
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.ui

ShellRoot {
    IpcHandler {
        target: "wallpaper"
        function open(): void {
            Picker.open();
        }
        function close(): void {
            Picker.close();
        }
        function toggle(): void {
            Picker.toggle();
        }
        function status(): string {
            return Picker.status();
        }
    }

    Variants {
        model: Quickshell.screens
        Scope {
            id: screenScope
            required property var modelData
            LazyLoader {
                active: Picker.mounted && screenScope.modelData === Quickshell.screens[0]
                onItemChanged: Picker.windowAlive = item !== null
                PickerWindow {
                    screen: screenScope.modelData
                }
            }
        }
    }

    Component.onCompleted: {
        // Eagerly initialize services; the UI itself remains unloaded until opened.
        console.info("Wallpaper UI ready; settings:", Preferences.configPath, "images:", Gallery.images.length);
        if (Quickshell.env("HYPR_WALLPAPER_OPEN") === "1")
            Picker.open();
    }
}
