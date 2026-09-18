//@ pragma ShellId hypr-wallpaper-input-probe
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    FloatingWindow {
        id: window
        title: "Wallpaper input probe"
        implicitWidth: 900
        implicitHeight: 600
        color: "#e8edef"
        property int clicks: 0
        property int keys: 0
        Item {
            id: content
            anchors.fill: parent
            focus: true
            Keys.onPressed: event => {
                ++window.keys;
                event.accepted = true;
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    ++window.clicks;
                    content.forceActiveFocus();
                }
            }
        }
    }
    IpcHandler {
        target: "probe"
        function status(): string {
            return JSON.stringify({ clicks: window.clicks, keys: window.keys });
        }
    }
}
