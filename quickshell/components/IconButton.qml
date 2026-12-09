import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services

AbstractButton {
    id: root
    property string iconName: "X"
    property color iconColor: highlighted ? Theme.accent : hovered ? Theme.text : Theme.muted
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
        color: root.down ? Theme.surfaceActive : root.highlighted ? Theme.accentSoft : root.hovered ? Theme.surfaceHover : "transparent"
        border.width: root.visualFocus ? 2 : (root.highlighted || root.hovered ? 1 : 0)
        border.color: root.visualFocus ? Theme.accent : root.highlighted ? Theme.accentBorder : Theme.borderSubtle
        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionDuration } }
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
            color: Theme.card
            radius: 8
            border.width: 1
            border.color: Theme.border
        }
    }
}
