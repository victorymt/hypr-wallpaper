import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

AbstractButton {
    id: root
    property string iconName: "X"
    property color iconColor: highlighted ? Theme.accentInk : Theme.text
    property bool highlighted: false
    implicitWidth: 36
    implicitHeight: 36
    Layout.fillWidth: false
    Layout.minimumWidth: implicitWidth
    Layout.maximumWidth: implicitWidth
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: text
    opacity: enabled ? 1 : 0.4
    background: Rectangle {
        radius: Theme.buttonRadius
        color: root.down ? Theme.accent : root.highlighted ? Theme.accent : root.hovered ? Theme.surfaceHover : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.accentInk
        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
    }
    contentItem: Item {
        Icon {
            anchors.centerIn: parent
            name: root.iconName
            color: root.iconColor
        }
    }
    ToolTip {
        parent: root
        visible: root.hovered && root.text.length > 0
        delay: 500
        text: root.text
        font.family: Theme.fontFamily
        font.pixelSize: 12
        contentItem: Text {
            text: root.text
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
        }
        background: Rectangle {
            color: Theme.surface
            radius: Theme.buttonRadius
            border.width: 1
            border.color: Theme.border
        }
    }
}
