import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

AbstractButton {
    id: root
    property bool busy: false
    implicitWidth: 130
    implicitHeight: 38
    Layout.fillWidth: false
    Layout.minimumWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: text
    opacity: enabled || busy ? 1 : 0.45
    scale: root.down ? 0.97 : 1.0
    Behavior on scale {
        NumberAnimation {
            duration: Theme.motionDuration
            easing.type: Easing.OutCubic
        }
    }
    background: Rectangle {
        radius: 11
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: root.down ? Qt.darker(Theme.accent, 1.04) : Qt.lighter(Theme.accent, root.hovered && root.enabled ? 1.12 : 1.05)
            }
            GradientStop {
                position: 1.0
                color: root.down ? Qt.darker(Theme.accent, 1.08) : Theme.accent
            }
        }
        border.width: root.visualFocus ? 2 : 1
        border.color: root.visualFocus ? Theme.highlight : "#38ffffff"
        Behavior on border.color { ColorAnimation { duration: Theme.motionDuration } }
    }
    contentItem: Item {
        Row {
            spacing: 8
            anchors.centerIn: parent
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                name: root.busy ? "LoaderCircle" : "Check"
                color: Theme.accentOnFill
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 800
                    loops: Animation.Infinite
                    running: root.busy && Preferences.animations
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.pixelSize: 13
                font.family: Theme.fontFamily
                font.weight: Font.DemiBold
                color: Theme.accentOnFill
            }
        }
    }
}
