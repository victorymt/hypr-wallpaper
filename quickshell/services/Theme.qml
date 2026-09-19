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

    // The thumbnail rail fades into the artwork instead of drawing a second
    // rounded panel behind the cards.
    readonly property color thumbnailRailFadeTop: "#00101820"
    readonly property color thumbnailRailFadeMid: "#58101820"
    readonly property color thumbnailRailFadeBottom: "#e607131b"
    readonly property color thumbnailRailEdgeGlow: "#7ab6d9d0"
    readonly property color thumbnailRailSurface: "#b20a1a22"
    readonly property color thumbnailRailBorder: "#b7d5e2de"
    readonly property color thumbnailRailSelected: accent
    readonly property color thumbnailRailGlow: Qt.rgba(accent.r, accent.g, accent.b, 0.76)
    readonly property color thumbnailRailShade: "#82030b14"
    readonly property color thumbnailRailDot: "#82b8d1cb"
    readonly property color thumbnailRailDotActive: "#dcfff7e9"

    readonly property int panelRadius: 24
    readonly property int cardRadius: 20
    readonly property int thumbnailRadius: 18
    readonly property int buttonRadius: 12
    readonly property int motionDuration: Preferences.animations ? Math.min(180, Preferences.duration) : 0
}
