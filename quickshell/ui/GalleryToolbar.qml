pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.services
import qs.components

Item {
    id: root
    property bool settingsOpen: false
    property string message: ""
    property bool hasErrors: false
    readonly property bool searchHasFocus: search.activeFocus
    readonly property bool compact: width < 650
    readonly property bool stacked: width < 1200
    readonly property real contentPadding: compact ? 12 : 16
    implicitHeight: stacked ? 112 : 64
    signal settingsRequested
    signal detailsRequested(Item origin)
    function focusSearch() { search.forceActiveFocus(); }
    function focusSettings() { settingsButton.forceActiveFocus(); }
    function focusDetails() { detailsButton.forceActiveFocus(); }
    RowLayout {
        id: toolbar
        x: root.contentPadding
        width: root.stacked ? parent.width - x * 2 : Math.min(610, parent.width * 0.42)
        height: root.stacked ? 52 : 64
        spacing: root.compact ? 8 : 14
        Rectangle {
            visible: !root.compact
            implicitWidth: 36
            implicitHeight: 36
            radius: 11
            color: Theme.accentSoft
            border.width: 1
            border.color: Theme.accentBorder
            Icon {
                anchors.centerIn: parent
                name: "Images"
                color: Theme.accent
                implicitWidth: 18
                implicitHeight: 18
            }
        }
        AbstractButton {
            id: all
            text: "全部图片"
            implicitWidth: root.compact ? 72 : 100
            implicitHeight: 36
            Layout.fillWidth: false
            Layout.maximumWidth: implicitWidth
            Accessible.name: text
            activeFocusOnTab: true
            hoverEnabled: true
            onClicked: Gallery.favoritesOnly = false
            contentItem: Item {
                Row {
                    spacing: 6
                    anchors.centerIn: parent
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: all.text
                        color: !Gallery.favoritesOnly ? Theme.accent : all.hovered ? Theme.text : Theme.muted
                        font.family: Theme.fontFamily
                        font.weight: Font.DemiBold
                        font.pixelSize: 12
                    }
                    Rectangle {
                        visible: !root.compact
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: allCount.implicitWidth + 10
                        implicitHeight: 18
                        radius: 6
                        color: Theme.surfaceInset
                        border.width: 1
                        border.color: Theme.borderSubtle
                        Text {
                            id: allCount
                            anchors.centerIn: parent
                            text: Gallery.images.length
                            color: !Gallery.favoritesOnly ? Theme.accent : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
            background: Rectangle {
                color: !Gallery.favoritesOnly ? Theme.accentSoft : all.hovered ? Theme.surfaceHover : "transparent"
                radius: Theme.buttonRadius
                border.width: all.visualFocus ? 2 : (!Gallery.favoritesOnly || all.hovered ? 1 : 0)
                border.color: all.visualFocus ? Theme.accent : !Gallery.favoritesOnly ? Theme.accentBorder : Theme.borderSubtle
                Behavior on color { ColorAnimation { duration: Theme.motionDuration } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionDuration } }
            }
        }
        IconButton {
            text: "只看收藏"
            iconName: "Heart"
            highlighted: Gallery.favoritesOnly
            onClicked: Gallery.favoritesOnly = !Gallery.favoritesOnly
        }
        Rectangle {
            visible: !root.compact
            implicitWidth: 1
            implicitHeight: 16
            color: Theme.borderSubtle
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: root.compact ? 72 : 120
            implicitHeight: 36
            radius: 11
            color: Theme.surfaceInset
            border.width: 1
            border.color: search.activeFocus ? Theme.accentBorder : Theme.border
            Behavior on border.color { ColorAnimation { duration: Theme.motionDuration } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 8
                Icon {
                    name: "Search"
                    implicitWidth: 15
                    implicitHeight: 15
                    color: search.activeFocus ? Theme.accent : Theme.muted
                }
                TextField {
                    id: search
                    Layout.fillWidth: true
                    Layout.minimumWidth: 48
                    implicitHeight: 36
                    padding: 0
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                    color: Theme.text
                    placeholderText: "搜索图片"
                    placeholderTextColor: Theme.subtle
                    selectionColor: Theme.accentSoft
                    selectedTextColor: Theme.text
                    background: Item {}
                    text: Gallery.query
                    onTextEdited: Gallery.query = text
                    Accessible.name: "搜索图片"
                    Keys.onReturnPressed: event => {
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: event => {
                        event.accepted = true;
                    }
                }
                IconButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    visible: Gallery.query.length > 0
                    text: "清除搜索"
                    iconName: "X"
                    onClicked: {
                        Gallery.query = "";
                        search.forceActiveFocus();
                    }
                }
            }
        }
        Rectangle {
            implicitWidth: 64
            implicitHeight: 28
            radius: 12
            color: Theme.surfaceInset
            border.width: 1
            border.color: Theme.borderSubtle
            Row {
                anchors.centerIn: parent
                Text {
                    text: String(Gallery.currentIndex + 1).padStart(2, "0")
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                    font.pixelSize: 11
                }
                Text {
                    text: " / " + String(Gallery.filtered.length).padStart(2, "0")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
            }
        }
        Rectangle {
            visible: !root.compact
            implicitWidth: 1
            implicitHeight: 16
            color: Theme.borderSubtle
            Layout.leftMargin: 8
            Layout.rightMargin: 8
        }
        IconButton {
            objectName: "refresh"
            text: "刷新图片库"
            iconName: "RotateCcw"
            enabled: !Gallery.loading
            onClicked: Gallery.refresh()
        }
        IconButton {
            text: "随机选择"
            iconName: "Shuffle"
            enabled: Gallery.filtered.length > 1
            onClicked: Gallery.random()
        }
    }
    RowLayout {
        x: root.stacked ? toolbar.x : toolbar.x + toolbar.width + 32
        y: root.stacked ? 52 : 0
        width: parent.width - x - toolbar.x
        height: root.stacked ? 60 : 64
        spacing: root.compact ? 4 : 10
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 3
            Control {
                id: filename
                objectName: "filename"
                Layout.fillWidth: true
                implicitHeight: 18
                activeFocusOnTab: true
                hoverEnabled: true
                Accessible.name: Gallery.selected?.name ?? "没有找到图片"
                Accessible.role: Accessible.StaticText
                TapHandler { onTapped: filename.forceActiveFocus() }
                contentItem: Text {
                    id: filenameText
                    text: filename.Accessible.name
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.DemiBold
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                background: Rectangle {
                    color: "transparent"
                    radius: 3
                    border.width: filename.visualFocus ? 1 : 0
                    border.color: Theme.accent
                }
                ToolTip {
                    visible: filenameText.truncated && (filename.hovered || filename.activeFocus)
                    delay: filename.activeFocus ? 0 : 500
                    text: filename.Accessible.name
                    width: Math.min(640, implicitWidth)
                    contentItem: Text {
                        text: filename.Accessible.name
                        wrapMode: Text.WrapAnywhere
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                    }
                    background: Rectangle { color: Theme.card; radius: 8; border.width: 1; border.color: Theme.border }
                }
            }
            Text {
                Layout.fillWidth: true
                text: root.message || (Gallery.selected ? Gallery.selected.width + " × " + Gallery.selected.height + " · " + Gallery.selected.name.split(".").pop().toUpperCase() : "")
                color: root.hasErrors ? Theme.error : root.message ? Theme.accent : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
        PaletteStrip {
            visible: root.width >= 750 && !!Gallery.selected && !root.hasErrors
            compact: root.stacked ? root.width < 880 : root.width < 1360
            Layout.rightMargin: 8
        }
        IconButton {
            id: detailsButton
            objectName: "errorDetails"
            visible: root.hasErrors
            text: "问题详情"
            iconName: "CircleAlert"
            iconColor: Theme.error
            onClicked: root.detailsRequested(detailsButton)
        }
        IconButton {
            text: "上一张"
            iconName: "ChevronLeft"
            enabled: Gallery.currentIndex > 0
            onClicked: Gallery.move(-1)
        }
        IconButton {
            text: "下一张"
            iconName: "ChevronRight"
            enabled: Gallery.currentIndex < Gallery.filtered.length - 1
            onClicked: Gallery.move(1)
        }
        IconButton {
            id: favoriteButton
            objectName: "favorite"
            text: Gallery.favorite(Gallery.selected) ? "取消收藏" : "收藏图片"
            iconName: "Heart"
            enabled: !Gallery.empty
            highlighted: Gallery.favorite(Gallery.selected)
            iconColor: Gallery.favorite(Gallery.selected) ? Theme.rose : favoriteButton.hovered ? Theme.text : Theme.muted
            onClicked: Preferences.toggleFavorite(Gallery.selected.path)
        }
        ActionButton {
            objectName: "apply"
            implicitWidth: root.compact ? 100 : 130
            text: ApplyService.busy ? "正在应用" : "应用壁纸"
            busy: ApplyService.busy
            enabled: Picker.canApply
            onClicked: Picker.requestApply()
        }
        IconButton {
            id: settingsButton
            objectName: "settings"
            text: "外观设置"
            iconName: "SlidersHorizontal"
            highlighted: root.settingsOpen
            onClicked: root.settingsRequested()
        }
        IconButton {
            text: "关闭"
            iconName: "X"
            onClicked: Picker.close()
        }
    }
}
