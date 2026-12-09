import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

ColumnLayout {
    id: root
    property string label: ""
    property string suffix: ""
    property int decimals: 0
    property alias from: slider.from
    property alias to: slider.to
    property alias stepSize: slider.stepSize
    property alias value: slider.value
    property alias focusControl: slider
    property Item nextFocus: null
    property Item previousFocus: null
    signal moved(real value)
    spacing: 10
    RowLayout {
        Layout.fillWidth: true
        Text {
            text: root.label
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
            Layout.fillWidth: true
        }
        Rectangle {
            implicitWidth: valueText.implicitWidth + 12
            implicitHeight: 20
            radius: 6
            color: Theme.accentSoft
            border.width: 1
            border.color: Theme.accentBorder
            Text {
                id: valueText
                anchors.centerIn: parent
                text: (root.decimals > 0 ? Number(slider.value).toFixed(root.decimals) : Math.round(slider.value)) + root.suffix
                color: Theme.accent
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
        }
    }
    Slider {
        id: slider
        objectName: root.objectName
        readonly property Item focusRevealItem: root
        KeyNavigation.tab: root.nextFocus
        KeyNavigation.backtab: root.previousFocus
        Layout.fillWidth: true
        implicitHeight: 20
        leftPadding: 0
        rightPadding: 0
        hoverEnabled: true
        onMoved: root.moved(value)
        Accessible.name: root.label
        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            height: 4
            radius: 2
            color: Theme.track
            Rectangle {
                width: parent.width * slider.visualPosition
                height: parent.height
                radius: 2
                color: Theme.accent
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: 16
            height: 16
            radius: 8
            color: slider.pressed ? Theme.accent : "#f0f5fa"
            border.width: slider.visualFocus ? 2 : 1.5
            border.color: slider.visualFocus ? Theme.accent : Theme.accentBorder
            scale: (slider.hovered || slider.pressed) && Preferences.animations ? 1.12 : 1.0
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionDuration
                    easing.type: Easing.OutCubic
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                radius: 2.5
                color: slider.pressed ? Theme.accentOnFill : Theme.accent
            }
        }
    }
}
