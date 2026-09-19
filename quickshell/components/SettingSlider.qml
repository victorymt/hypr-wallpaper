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
    spacing: 12
    RowLayout {
        Layout.fillWidth: true
        Text {
            text: root.label
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
            Layout.fillWidth: true
        }
        Text {
            text: (root.decimals > 0 ? Number(slider.value).toFixed(root.decimals) : Math.round(slider.value)) + root.suffix
            color: Theme.accentInk
            font.family: Theme.fontFamily
            font.pixelSize: 12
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
        onMoved: root.moved(value)
        Accessible.name: root.label
        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            height: 6
            radius: 3
            color: Theme.track
            Rectangle {
                width: parent.width * slider.visualPosition
                height: parent.height
                radius: 3
                color: Theme.accent
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: 20
            height: 20
            radius: 10
            color: slider.pressed ? Theme.accent : Theme.surface
            border.width: 2
            border.color: slider.visualFocus ? Theme.accentInk : Qt.darker(Theme.accent, 1.15)
            Rectangle {
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: Theme.accentInk
            }
        }
    }
}
