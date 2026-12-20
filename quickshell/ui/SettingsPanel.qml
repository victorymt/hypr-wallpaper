pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.components

FocusScope {
    id: root
    signal closeRequested
    implicitWidth: 294
    implicitHeight: 690
    onVisibleChanged: {
        if (visible) {
            scroll.contentY = 0;
            closeButton.forceActiveFocus();
        }
    }
    function revealTarget(item) {
        if (!item) return null;
        const target = item.focusRevealItem ?? item;
        for (let parent = target; parent; parent = parent.parent) {
            if (parent === content) return target;
        }
        return null;
    }
    function ensureFocusedVisible() {
        if (!visible) return;
        const target = revealTarget(root.Window.window?.activeFocusItem);
        if (!target) return;
        const position = target.mapToItem(content, 0, 0);
        const top = position.y - 8;
        const bottom = position.y + target.height + 8;
        let next = scroll.contentY;
        if (top < next) next = top;
        else if (bottom > next + scroll.height) next = bottom - scroll.height;
        scroll.contentY = Math.max(0, Math.min(Math.max(0, scroll.contentHeight - scroll.height), next));
    }
    function scrollSnapshot() {
        const target = revealTarget(root.Window.window?.activeFocusItem);
        const y = target ? target.mapToItem(content, 0, 0).y : 0;
        return {contentY: scroll.contentY, viewportHeight: scroll.height, contentHeight: scroll.contentHeight,
            focusVisible: !target || (y >= scroll.contentY - 1 && y + target.height <= scroll.contentY + scroll.height + 1)};
    }
    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged() { Qt.callLater(root.ensureFocusedVisible); }
    }
    Rectangle {
        x: 0
        y: 6
        width: parent.width
        height: parent.height
        color: Theme.shadow
        radius: Theme.cardRadius
    }
    ClippingRectangle {
        anchors.fill: parent
        color: Theme.card
        radius: Theme.cardRadius
        border.width: 1
        border.color: Theme.border
        contentUnderBorder: true

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: 1
            color: Theme.highlight
            opacity: 0.65
        }
    }
    RowLayout {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 18
        anchors.leftMargin: 20
        anchors.rightMargin: 16
        height: 36
        spacing: 10
        Rectangle {
            implicitWidth: 30
            implicitHeight: 30
            radius: 9
            color: Theme.accentSoft
            border.width: 1
            border.color: Theme.accentBorder
            Icon {
                anchors.centerIn: parent
                name: "SlidersHorizontal"
                color: Theme.accent
                implicitWidth: 15
                implicitHeight: 15
            }
        }
        Text {
            text: "外观"
            font.weight: Font.DemiBold
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 14
            Layout.fillWidth: true
        }
        IconButton {
            id: closeButton
            objectName: "closeButton"
            KeyNavigation.tab: animations
            KeyNavigation.backtab: reset
            iconName: "X"
            text: "关闭设置"
            onClicked: root.closeRequested()
        }
    }
    Rectangle {
        id: headerDivider
        anchors.top: header.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        height: 1
        color: Theme.borderSubtle
    }
    Flickable {
        id: scroll
        anchors.top: headerDivider.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.bottomMargin: 20
        anchors.leftMargin: 20
        anchors.rightMargin: 10
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar {
            id: settingsScrollBar
            activeFocusOnTab: false
            policy: scroll.contentHeight > scroll.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: settingsScrollBar.pressed ? "#75ffffff" : "#38ffffff"
            }
            background: Item {}
        }
        onHeightChanged: Qt.callLater(root.ensureFocusedVisible)
        clip: true
        contentHeight: content.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: content
            width: scroll.width - 12
            spacing: 16
            Text {
                text: "动效与浏览"
                color: Theme.subtle
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "界面动画"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    Layout.fillWidth: true
                }
                Switch {
                    id: animations
                    readonly property Item focusRevealItem: parent
                    objectName: "animations"
                    KeyNavigation.tab: sizeSlider.focusControl
                    KeyNavigation.backtab: closeButton
                    checked: Preferences.animations
                    onToggled: Preferences.animations = checked
                    Accessible.name: "界面动画"
                    implicitWidth: 36
                    implicitHeight: 24
                    indicator: Rectangle {
                        x: 0
                        y: 2
                        width: 36
                        height: 20
                        radius: 10
                        color: animations.checked ? Theme.accent : Theme.track
                        border.width: animations.visualFocus ? 2 : 0
                        border.color: Theme.highlight
                        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        Rectangle {
                            x: animations.checked ? 19 : 3
                            y: 3
                            width: 14
                            height: 14
                            radius: 7
                            color: animations.checked ? Theme.accentOnFill : "#dce4ee"
                            Behavior on x {
                                NumberAnimation {
                                    duration: Preferences.motionDuration
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        }
                    }
                }
            }
            SettingSlider {
                id: sizeSlider
                objectName: "sizeSlider"
                nextFocus: spacingSlider.focusControl
                previousFocus: animations
                label: "缩略图大小"
                from: 96
                to: 192
                stepSize: 8
                value: Preferences.thumbnailHeight
                Layout.fillWidth: true
                onMoved: value => Preferences.thumbnailHeight = value
            }
            SettingSlider {
                id: spacingSlider
                objectName: "spacingSlider"
                nextFocus: visibleSlider.focusControl
                previousFocus: sizeSlider.focusControl
                label: "缩略图间距"
                suffix: " px"
                from: 4
                to: 32
                stepSize: 2
                value: Preferences.thumbnailSpacing
                Layout.fillWidth: true
                onMoved: value => Preferences.thumbnailSpacing = value
            }
            SettingSlider {
                id: visibleSlider
                objectName: "visibleSlider"
                nextFocus: scaleSlider.focusControl
                previousFocus: spacingSlider.focusControl
                label: "一次可见数量"
                from: 3
                to: 11
                stepSize: 2
                value: Preferences.visibleCount
                Layout.fillWidth: true
                onMoved: value => Preferences.visibleCount = value
            }
            SettingSlider {
                id: scaleSlider
                objectName: "scaleSlider"
                nextFocus: inertiaSlider.focusControl
                previousFocus: visibleSlider.focusControl
                label: "中心图片放大"
                suffix: "×"
                decimals: 2
                from: 1
                to: 1.5
                stepSize: 0.05
                value: Preferences.centerScale
                Layout.fillWidth: true
                onMoved: value => Preferences.centerScale = value
            }
            SettingSlider {
                id: inertiaSlider
                objectName: "inertiaSlider"
                nextFocus: snapSlider.focusControl
                previousFocus: scaleSlider.focusControl
                label: "拖动惯性"
                decimals: 2
                from: 0
                to: 1.5
                stepSize: 0.05
                value: Preferences.inertia
                Layout.fillWidth: true
                onMoved: value => Preferences.inertia = value
            }
            SettingSlider {
                id: snapSlider
                objectName: "snapSlider"
                nextFocus: sensitivitySlider.focusControl
                previousFocus: inertiaSlider.focusControl
                label: "吸附强度"
                decimals: 2
                from: 0.1
                to: 1
                stepSize: 0.05
                value: Preferences.snapStrength
                Layout.fillWidth: true
                onMoved: value => Preferences.snapStrength = value
            }
            SettingSlider {
                id: sensitivitySlider
                objectName: "sensitivitySlider"
                nextFocus: durationSlider.focusControl
                previousFocus: snapSlider.focusControl
                label: "鼠标拖动灵敏度"
                suffix: "×"
                decimals: 1
                from: 0.5
                to: 2
                stepSize: 0.1
                value: Preferences.dragSensitivity
                Layout.fillWidth: true
                onMoved: value => Preferences.dragSensitivity = value
            }
            SettingSlider {
                id: durationSlider
                objectName: "durationSlider"
                nextFocus: infiniteSwitch
                previousFocus: sensitivitySlider.focusControl
                label: "动画时长"
                suffix: " ms"
                from: 100
                to: 500
                stepSize: 20
                value: Preferences.duration
                Layout.fillWidth: true
                onMoved: value => Preferences.duration = value
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "无限滚动"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    Layout.fillWidth: true
                }
                Switch {
                    id: infiniteSwitch
                    readonly property Item focusRevealItem: parent
                    objectName: "infiniteSwitch"
                    KeyNavigation.tab: borderSwitch
                    KeyNavigation.backtab: durationSlider.focusControl
                    checked: Preferences.infiniteLoop
                    onToggled: Preferences.infiniteLoop = checked
                    Accessible.name: "无限滚动"
                    implicitWidth: 36
                    implicitHeight: 24
                    indicator: Rectangle {
                        x: 0; y: 2; width: 36; height: 20; radius: 10
                        color: infiniteSwitch.checked ? Theme.accent : Theme.track
                        border.width: infiniteSwitch.visualFocus ? 2 : 0
                        border.color: Theme.highlight
                        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        Rectangle {
                            x: infiniteSwitch.checked ? 19 : 3; y: 3; width: 14; height: 14; radius: 7
                            color: infiniteSwitch.checked ? Theme.accentOnFill : "#dce4ee"
                            Behavior on x {
                                NumberAnimation {
                                    duration: Preferences.motionDuration
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
            }
            Text {
                text: "主图预览"
                color: Theme.subtle
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "主图边框"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    Layout.fillWidth: true
                }
                Switch {
                    id: borderSwitch
                    readonly property Item focusRevealItem: parent
                    objectName: "borderSwitch"
                    KeyNavigation.tab: radiusSlider.focusControl
                    KeyNavigation.backtab: infiniteSwitch
                    checked: Preferences.previewBorder
                    onToggled: Preferences.previewBorder = checked
                    Accessible.name: "主图边框"
                    implicitWidth: 36
                    implicitHeight: 24
                    indicator: Rectangle {
                        x: 0; y: 2; width: 36; height: 20; radius: 10
                        color: borderSwitch.checked ? Theme.accent : Theme.track
                        border.width: borderSwitch.visualFocus ? 2 : 0
                        border.color: Theme.highlight
                        Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        Rectangle {
                            x: borderSwitch.checked ? 19 : 3; y: 3; width: 14; height: 14; radius: 7
                            color: borderSwitch.checked ? Theme.accentOnFill : "#dce4ee"
                            Behavior on x {
                                NumberAnimation {
                                    duration: Preferences.motionDuration
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                        }
                    }
                }
            }
            SettingSlider {
                id: radiusSlider
                objectName: "radiusSlider"
                nextFocus: Preferences.previewBorder ? borderWidthSlider.focusControl : swatches.itemAt(0)
                previousFocus: borderSwitch
                label: "主图圆角"
                suffix: " px"
                from: 0
                to: 32
                stepSize: 2
                value: Preferences.previewRadius
                Layout.fillWidth: true
                onMoved: value => Preferences.previewRadius = value
            }
            SettingSlider {
                id: borderWidthSlider
                enabled: Preferences.previewBorder
                opacity: enabled ? 1 : 0.4
                objectName: "borderWidthSlider"
                nextFocus: swatches.itemAt(0)
                previousFocus: radiusSlider.focusControl
                label: "边框宽度"
                suffix: " px"
                from: 0
                to: 4
                stepSize: 1
                value: Preferences.previewBorderWidth
                Layout.fillWidth: true
                onMoved: value => Preferences.previewBorderWidth = value
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
            }
            Text {
                text: "主题强调色"
                color: Theme.subtle
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "强调色"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    Layout.fillWidth: true
                }
                Repeater {
                    id: swatches
                    model: [
                        {
                            name: "mint",
                            label: "薄荷绿",
                            color: Theme.mint
                        },
                        {
                            name: "ice",
                            label: "天空蓝",
                            color: Theme.ice
                        },
                        {
                            name: "rose",
                            label: "蜜桃粉",
                            color: Theme.rose
                        },
                        {
                            name: "wallpaper",
                            label: "自动跟随选中壁纸",
                            color: Theme.mint
                        }
                    ]
                    AbstractButton {
                        id: swatch
                        objectName: modelData.name + "Swatch"
                        required property var modelData
                        required property int index
                        KeyNavigation.tab: index < swatches.count - 1 ? swatches.itemAt(index + 1) : reset
                        KeyNavigation.backtab: index > 0 ? swatches.itemAt(index - 1) : Preferences.previewBorder ? borderWidthSlider.focusControl : radiusSlider.focusControl
                        readonly property bool automatic: modelData.name === "wallpaper"
                        implicitWidth: automatic ? 52 : 30
                        implicitHeight: 30
                        hoverEnabled: true
                        ToolTip.visible: hovered || visualFocus
                        ToolTip.text: modelData.label
                        ToolTip.delay: 400
                        Accessible.name: modelData.label
                        activeFocusOnTab: true
                        onClicked: Preferences.accentName = modelData.name
                        contentItem: Item {
                            Text {
                                anchors.centerIn: parent
                                visible: swatch.automatic
                                text: "自动"
                                color: swatch.automatic && Preferences.accentName === "wallpaper" ? Theme.accent : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                visible: !swatch.automatic
                                width: 20
                                height: 20
                                radius: 10
                                color: swatch.modelData.color
                                Icon {
                                    anchors.centerIn: parent
                                    visible: Preferences.accentName === swatch.modelData.name
                                    name: "Check"
                                    color: Theme.accentOnFill
                                    width: 12
                                    height: 12
                                }
                            }
                        }
                        background: Rectangle {
                            radius: 15
                            color: swatch.hovered ? Theme.surfaceHover : "transparent"
                            border.width: Preferences.accentName === swatch.modelData.name || swatch.visualFocus ? 1.5 : 0
                            border.color: swatch.visualFocus ? Theme.highlight : Theme.accentBorder
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderSubtle
            }
            AbstractButton {
                id: reset
                objectName: "reset"
                KeyNavigation.tab: closeButton
                KeyNavigation.backtab: swatches.itemAt(swatches.count - 1)
                Layout.fillWidth: true
                implicitHeight: 36
                hoverEnabled: true
                text: "恢复默认"
                Accessible.name: text
                activeFocusOnTab: true
                onClicked: Preferences.resetAppearance()
                background: Rectangle {
                    color: reset.down ? Theme.surfaceActive : reset.hovered ? Theme.surfaceHover : Theme.surfaceInset
                    radius: Theme.buttonRadius
                    border.width: reset.visualFocus ? 2 : 1
                    border.color: reset.visualFocus ? Theme.accent : Theme.border
                    Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionDuration } }
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 8
                        Icon {
                            name: "RotateCcw"
                            color: reset.hovered ? Theme.text : Theme.muted
                            width: 14
                            height: 14
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: reset.text
                            color: reset.hovered ? Theme.text : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }
}
