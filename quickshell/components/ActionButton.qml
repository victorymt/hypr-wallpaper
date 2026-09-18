import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

AbstractButton {
    id: root
    property bool busy: false
    implicitWidth: 130
    implicitHeight: 42
    Layout.fillWidth: false
    Layout.minimumWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: text
    opacity: enabled || busy ? 1 : 0.45
    background: Rectangle {
        radius: 14
        color: root.down ? Qt.darker(Theme.accent, 1.04) : root.hovered && root.enabled ? Qt.lighter(Theme.accent, 1.05) : Theme.accent
        border.width: root.visualFocus ? 2 : 1
        border.color: root.visualFocus ? Theme.accentInk : Theme.highlight
        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: -3
            radius: parent.radius
            color: Theme.shadow
            z: -1
        }
    }
    contentItem: Item {
        Row {
            spacing: 9
            anchors.centerIn: parent
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.busy ? "LoaderCircle" : "Check"
                color: Theme.text
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 800
                    loops: Animation.Infinite
                    running: root.busy && Preferences.animations
                }
            }
            Text {
                text: root.text
                font.pixelSize: 13
                font.family: Theme.fontFamily
                font.weight: Font.DemiBold
                color: Theme.text
            }
        }
    }
}
