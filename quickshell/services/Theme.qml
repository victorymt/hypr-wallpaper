pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root
    readonly property string fontFamily: "Adwaita Sans"

    readonly property color panel: "#e00e131b"
    readonly property color panelTop: "#ec161d28"
    readonly property color panelBottom: "#f0090d14"
    readonly property color card: "#eb131923"
    readonly property color surface: "#1a222f"
    readonly property color surfaceInset: "#cc0a0e15"
    readonly property color surfaceHover: "#1affffff"
    readonly property color surfaceActive: "#26ffffff"
    readonly property color thumbnail: "#151c26"
    readonly property color text: "#eef3f8"
    readonly property color muted: "#8f9fb3"
    readonly property color subtle: "#657488"
    readonly property color border: "#22ffffff"
    readonly property color borderSubtle: "#14ffffff"
    readonly property color highlight: "#33ffffff"
    readonly property color previewBorderColor: "#4dffffff"
    readonly property color shadow: "#7802050a"
    readonly property color track: "#26ffffff"
    readonly property color mint: "#6ee7b7"
    readonly property color ice: "#7dd3fc"
    readonly property color rose: "#fda4af"
    readonly property color butter: "#fde68a"
    readonly property color error: "#f87171"
    readonly property color errorSoft: "#28f87171"
    property color accent: Preferences.accentName === "wallpaper" ? (PalettePreview.primary || mint)
        : Preferences.accentName === "ice" ? ice : Preferences.accentName === "rose" ? rose : mint
    Behavior on accent { ColorAnimation { duration: root.motionDuration } }
    readonly property color accentInk: accent
    readonly property color accentOnFill: "#0a1418"
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
    readonly property color accentBorder: Qt.rgba(accent.r, accent.g, accent.b, 0.45)

    // The thumbnail rail fades smoothly into the smoked-glass dock.
    readonly property color thumbnailRailFadeTop: "#00090d14"
    readonly property color thumbnailRailFadeMid: "#44090d14"
    readonly property color thumbnailRailFadeBottom: "#b8070a10"
    readonly property color thumbnailRailEdgeGlow: Qt.rgba(accent.r, accent.g, accent.b, 0.45)
    readonly property color thumbnailRailSurface: "#141b26"
    readonly property color thumbnailRailBorder: "#29ffffff"
    readonly property color thumbnailRailSelected: accent
    readonly property color thumbnailRailGlow: Qt.rgba(accent.r, accent.g, accent.b, 0.55)
    readonly property color thumbnailRailShade: "#6605080f"
    readonly property color thumbnailRailDot: "#45ffffff"
    readonly property color thumbnailRailDotActive: accent

    readonly property int panelRadius: 22
    readonly property int cardRadius: 18
    readonly property int thumbnailRadius: 14
    readonly property int buttonRadius: 10
    readonly property int motionDuration: Preferences.animations ? Math.min(180, Preferences.duration) : 0
}
