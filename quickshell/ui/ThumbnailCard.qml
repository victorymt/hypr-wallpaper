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
    Keys.onReturnPressed: event => { if (!event.isAutoRepeat) applyRequested(); }
    Keys.onEnterPressed: event => { if (!event.isAutoRepeat) applyRequested(); }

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
                    color: thumb.imageError ? Theme.surfaceHover : Theme.thumbnail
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
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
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
                    opacity: thumb.selected ? 1 : thumb.hovered ? 0.98 : 0.9
                    Behavior on opacity {
                        NumberAnimation {
                            duration: thumb.animations ? thumb.motionDuration : 0
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.thumbnailRailShade
                    opacity: 0.06 + thumb.edgeWeight * 0.34
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: parent.height * 0.44
                    opacity: thumb.selected || thumb.hovered ? 0.92 : 0.45
                    Behavior on opacity {
                        NumberAnimation {
                            duration: thumb.animations ? thumb.motionDuration : 0
                        }
                    }
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#00060a10" }
                        GradientStop { position: 1.0; color: "#d8060a10" }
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
                anchors.margins: -3
                color: "transparent"
                radius: Theme.thumbnailRadius + 3
                border.width: 2
                border.color: Theme.thumbnailRailGlow
                opacity: 0.45
            }
            Rectangle {
                anchors.fill: artworkFrame
                color: "transparent"
                radius: Theme.thumbnailRadius
                border.width: thumb.selected ? 2 : 1
                border.color: thumb.selected ? Theme.thumbnailRailSelected : thumb.hovered ? "#66ffffff" : Theme.thumbnailRailBorder
            }
            Rectangle {
                visible: thumb.selected
                anchors {
                    right: artworkFrame.right
                    top: artworkFrame.top
                    margins: 8
                }
                width: 22
                height: 22
                radius: 11
                color: Theme.accent
                border.width: 1
                border.color: "#33000000"
                Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    name: "Check"
                    color: Theme.accentOnFill
                }
            }
            Text {
                anchors {
                    left: artworkFrame.left
                    right: artworkFrame.right
                    bottom: artworkFrame.bottom
                    leftMargin: 10
                    rightMargin: thumb.favorite ? 34 : 10
                    bottomMargin: 9
                }
                visible: thumb.selected || thumb.hovered
                text: thumb.item.name
                elide: Text.ElideRight
                font.pixelSize: 11
                font.weight: Font.Medium
                font.family: Theme.fontFamily
                color: "#f4f7fb"
            }
            Rectangle {
                visible: thumb.favorite
                anchors {
                    right: artworkFrame.right
                    bottom: artworkFrame.bottom
                    margins: 8
                }
                width: 22
                height: 22
                radius: 11
                color: "#a80c1118"
                border.width: 1
                border.color: "#26ffffff"
                Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    name: "Heart"
                    color: Theme.rose
                }
            }
        }
    }

    background: Rectangle {
        color: "transparent"
    }
}
