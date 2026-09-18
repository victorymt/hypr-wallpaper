pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    readonly property string fontFamily: "Adwaita Sans"

    readonly property color panel: "#edfff9ef"
    readonly property color card: "#fafcf8f1"
    readonly property color surface: "#fffdf8"
    readonly property color surfaceHover: "#f1eee3"
    readonly property color thumbnail: "#e3e9df"
    readonly property color text: "#354b50"
    readonly property color muted: "#62736d"
    readonly property color border: "#d6dfd2"
    readonly property color highlight: "#ffffff"
    readonly property color shadow: "#16354b50"
    readonly property color track: "#dce3d7"
    readonly property color mint: "#bee3d2"
    readonly property color ice: "#c0dfee"
    readonly property color rose: "#f3cebf"
    readonly property color butter: "#f3e3ac"
    readonly property color error: "#a34d40"
    readonly property color accent: Preferences.accentName === "ice" ? ice : Preferences.accentName === "rose" ? rose : mint
    // Pastels are fills; these darker companions keep text and focus rings legible.
    readonly property color accentInk: Preferences.accentName === "ice" ? "#366c87" : Preferences.accentName === "rose" ? "#93513e" : "#396e59"

    readonly property int panelRadius: 24
    readonly property int cardRadius: 20
    readonly property int thumbnailRadius: 18
    readonly property int buttonRadius: 12
    readonly property int motionDuration: Preferences.animations ? Math.min(180, Preferences.duration) : 0
}
