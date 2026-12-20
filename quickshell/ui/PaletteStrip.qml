pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

Control {
    id: root
    objectName: "paletteStrip"
    property bool compact: false
    readonly property bool ready: PalettePreview.state === "ready"
    readonly property string label: ready ? (Picker.previewing ? "已选配色" : "壁纸配色")
        : PalettePreview.state === "loading" ? "正在取色" : "暂无配色"
    implicitHeight: 36
    implicitWidth: compact ? 108 : 172
    Layout.minimumWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    hoverEnabled: true
    Accessible.role: Accessible.StaticText
    Accessible.name: label + " " + PalettePreview.colors.join(" ")
    ToolTip.visible: hovered && ready
    ToolTip.delay: 360
    ToolTip.text: ["主色", "辅助色", "第三色", "背景", "文字"].map((name, i) => name + "  " + (PalettePreview.colors[i] ?? "")).join("\n")
    contentItem: Row {
        spacing: 12
        Text {
            visible: !root.compact
            anchors.verticalCenter: parent.verticalCenter
            width: 52
            font.family: Theme.fontFamily
            font.pixelSize: 12
            text: root.label
            color: Theme.muted
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: 18
                    height: 18
                    radius: 9
                    color: PalettePreview.colors[index] ?? Theme.surfaceActive
                    border.color: Theme.highlight
                    Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                }
            }
        }
    }
}
