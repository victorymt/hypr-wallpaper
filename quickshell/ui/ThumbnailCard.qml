pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Widgets
import qs.services
import qs.components

AbstractButton {
    id: thumb
    required property var item
    property bool selected: false
    property bool favorite: false
    property string imageUrl: ""
    property string imageError: ""
    property real artworkHeight: 144
    property real scaleValue: 1
    property real waveOffset: 0
    property real waveWeight: 0
    property bool animations: true
    property int motionDuration: 220
    readonly property string thumbnailState: thumbnailImage.status === Image.Ready ? "ready"
        : thumbnailImage.status === Image.Error ? "error" : "loading"
    signal decoded
    signal applyRequested
    padding: 0
    z: scaleValue + waveWeight
    hoverEnabled: true
    activeFocusOnTab: false
    Behavior on scaleValue {
        NumberAnimation {
            duration: thumb.animations ? Math.min(160, thumb.motionDuration) : 0
            easing.type: Easing.OutCubic
        }
    }
    Accessible.name: item.name
    Accessible.role: Accessible.ListItem
    Accessible.selected: selected
    Keys.onReturnPressed: applyRequested()
    Keys.onEnterPressed: applyRequested()
    contentItem: ClippingRectangle {
        radius: Theme.thumbnailRadius
        color: Theme.thumbnail
        clip: true
        // Only the artwork moves; the button's hit area stays stable.
        transform: [
            Scale {
                origin.x: thumb.width / 2
                origin.y: thumb.artworkHeight / 2
                xScale: thumb.scaleValue
                yScale: thumb.scaleValue
            },
            Translate {
                y: thumb.waveOffset
                Behavior on y {
                    NumberAnimation {
                        duration: thumb.animations ? Math.min(180, thumb.motionDuration) : 0
                        easing.type: Easing.OutCubic
                    }
                }
            }
        ]
        Rectangle {
            id: thumbnailPlaceholder
            anchors.fill: parent
            visible: !thumbnailImage.visible
            color: thumb.imageError ? Theme.surfaceHover : Theme.thumbnail
            opacity: 0.92
            Icon {
                anchors.centerIn: parent
                name: thumb.imageError ? "ImageOff" : "LoaderCircle"
                color: thumb.imageError ? Theme.muted : Theme.accentInk
                width: 24
                height: 24
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    running: thumbnailPlaceholder.visible && !thumb.imageError && thumb.animations
                }
            }
            Text {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    leftMargin: 10
                    rightMargin: 10
                    bottomMargin: 10
                }
                text: thumb.item.name
                elide: Text.ElideMiddle
                horizontalAlignment: Text.AlignHCenter
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 9
            }
        }
        Image {
            id: thumbnailImage
            onStatusChanged: thumb.decoded()
            anchors.fill: parent
            source: thumb.imageUrl
            sourceSize: Qt.size(480, 300)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: status === Image.Ready
            opacity: thumb.selected ? 1 : thumb.hovered ? 0.98 : 0.82
            Behavior on opacity {
                NumberAnimation {
                    duration: thumb.motionDuration
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            radius: Theme.thumbnailRadius
            border.width: thumb.selected ? 3 : 1
            border.color: thumb.selected ? Theme.accent : Theme.border
        }
        Rectangle {
            visible: thumb.selected
            anchors {
                right: parent.right
                top: parent.top
                margins: 12
            }
            width: 24
            height: 24
            radius: 12
            color: Theme.accent
            border.width: 1
            border.color: Theme.highlight
            Icon {
                anchors.centerIn: parent
                width: 13
                height: 13
                name: "Check"
                color: Theme.text
            }
        }
        Text {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: 14
                rightMargin: 36
                bottomMargin: 12
            }
            visible: thumb.selected || thumb.hovered
            text: thumb.item.name
            elide: Text.ElideRight
            font.pixelSize: 10
            font.family: Theme.fontFamily
            color: "white"
            style: Text.Outline
            styleColor: "#a0000000"
        }
        Icon {
            visible: thumb.favorite
            anchors {
                right: parent.right
                bottom: parent.bottom
                rightMargin: 12
                bottomMargin: 12
            }
            width: 14
            height: 14
            name: "Heart"
            color: Theme.rose
        }
    }
    background: Rectangle {
        color: "transparent"
    }
}
