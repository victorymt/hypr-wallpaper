pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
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
    property real rotationAngle: 0
    property real visualOpacity: 1
    property real visualBlur: 0
    property real edgeWeight: 0
    property real depthValue: 1
    property bool animations: true
    property int motionDuration: 220
    readonly property string thumbnailState: thumbnailImage.status === Image.Ready ? "ready"
        : thumbnailImage.status === Image.Error ? "error" : "loading"
    signal decoded
    signal applyRequested
    padding: 0
    // The delegate stays in the list's original geometry. Only visualLayer is
    // transformed, so the pointer target does not move with the coverflow.
    z: depthValue
    hoverEnabled: true
    activeFocusOnTab: false
    Behavior on scaleValue {
        NumberAnimation {
            duration: thumb.animations ? Math.min(180, thumb.motionDuration) : 0
            easing.type: Easing.OutCubic
        }
    }
    Behavior on rotationAngle {
        NumberAnimation {
            duration: thumb.animations ? Math.min(180, thumb.motionDuration) : 0
            easing.type: Easing.OutCubic
        }
    }
    Behavior on visualOpacity {
        NumberAnimation {
            duration: thumb.animations ? Math.min(180, thumb.motionDuration) : 0
            easing.type: Easing.OutCubic
        }
    }
    Behavior on visualBlur {
        NumberAnimation {
            duration: thumb.animations ? Math.min(180, thumb.motionDuration) : 0
            easing.type: Easing.OutCubic
        }
    }
    Accessible.name: item.name
    Accessible.role: Accessible.ListItem
    Accessible.selected: selected
    Keys.onReturnPressed: applyRequested()
    Keys.onEnterPressed: applyRequested()

    contentItem: Item {
        id: visualViewport
        clip: false
        opacity: thumb.visualOpacity

        Item {
            id: visualLayer
            anchors.top: parent.top
            width: parent.width
            height: thumb.artworkHeight
            transform: [
                Scale {
                    origin.x: visualLayer.width / 2
                    origin.y: visualLayer.height / 2
                    xScale: thumb.scaleValue
                    yScale: thumb.scaleValue
                },
                Rotation {
                    origin.x: visualLayer.width / 2
                    origin.y: visualLayer.height / 2
                    angle: thumb.rotationAngle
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

            ClippingRectangle {
                id: artworkFrame
                anchors.fill: parent
                radius: Theme.thumbnailRadius
                color: Theme.thumbnailRailSurface
                clip: true

                Rectangle {
                    id: thumbnailPlaceholder
                    anchors.fill: parent
                    visible: !thumbnailImage.visible
                    color: thumb.imageError ? Theme.surfaceHover : Theme.thumbnailRailSurface
                    opacity: 0.94
                    Icon {
                        anchors.centerIn: parent
                        name: thumb.imageError ? "ImageOff" : "LoaderCircle"
                        color: thumb.imageError ? Theme.muted : Theme.accent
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
                        color: Theme.highlight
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
                    opacity: thumb.selected ? 1 : thumb.hovered ? 0.96 : 0.86
                    Behavior on opacity {
                        NumberAnimation {
                            duration: thumb.animations ? thumb.motionDuration : 0
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.thumbnailRailShade
                    opacity: 0.12 + thumb.edgeWeight * 0.48
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * 0.34
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#00030b12" }
                        GradientStop { position: 1.0; color: "#bd030a12" }
                    }
                }
            }

            // A soft duplicate keeps distant cards atmospheric while their
            // original image remains available for crisp edge clipping.
            MultiEffect {
                anchors.fill: artworkFrame
                source: artworkFrame
                visible: thumb.visualBlur > 0.01
                opacity: Math.min(0.42, thumb.visualBlur * 1.2)
                autoPaddingEnabled: false
                blurEnabled: true
                blur: thumb.visualBlur
                blurMax: 32
                blurMultiplier: 1
            }

            Rectangle {
                visible: thumb.selected
                anchors.fill: artworkFrame
                anchors.margins: -5
                color: "transparent"
                radius: Theme.thumbnailRadius + 5
                border.width: 2
                border.color: Theme.thumbnailRailGlow
                opacity: 0.42
            }
            Rectangle {
                anchors.fill: artworkFrame
                color: "transparent"
                radius: Theme.thumbnailRadius
                border.width: thumb.selected ? 3 : 1
                border.color: thumb.selected ? Theme.thumbnailRailSelected : Theme.thumbnailRailBorder
                opacity: thumb.selected ? 1 : 0.76
            }
            Rectangle {
                visible: thumb.selected
                anchors {
                    right: artworkFrame.right
                    top: artworkFrame.top
                    margins: 12
                }
                width: 24
                height: 24
                radius: 12
                color: Theme.thumbnailRailSelected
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
                    left: artworkFrame.left
                    right: artworkFrame.right
                    bottom: artworkFrame.bottom
                    leftMargin: 14
                    rightMargin: 36
                    bottomMargin: 12
                }
                visible: thumb.selected || thumb.hovered
                text: thumb.item.name
                elide: Text.ElideRight
                font.pixelSize: 10
                font.family: Theme.fontFamily
                color: Theme.highlight
                style: Text.Outline
                styleColor: "#c0000710"
            }
            Icon {
                visible: thumb.favorite
                anchors {
                    right: artworkFrame.right
                    bottom: artworkFrame.bottom
                    rightMargin: 12
                    bottomMargin: 12
                }
                width: 14
                height: 14
                name: "Heart"
                color: Theme.rose
            }
        }
    }

    background: Rectangle {
        color: "transparent"
    }
}
