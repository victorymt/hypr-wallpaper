pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Rectangle {
    id: root
    property int thumbnailHeight: Preferences.thumbnailHeight
    property bool settingsOpen: false
    property bool hasErrors: false
    property string errorMessage: ""
    signal settingsRequested
    signal detailsRequested(Item origin)
    signal hoverPreviewRequested(var item)
    signal hoverPreviewCleared
    readonly property bool searchHasFocus: toolbar.searchHasFocus
    readonly property real cornerRadius: Theme.panelRadius
    readonly property real contentPadding: width < 650 ? 12 : 16
    readonly property int toolbarHeight: toolbar.implicitHeight
    readonly property int hoverCandidateId: carousel.hoverCandidateId
    readonly property string message: errorMessage || Picker.toast
    height: toolbarHeight + carousel.implicitHeight
    color: Theme.panel
    radius: cornerRadius
    border.width: 1
    border.color: Theme.highlight
    function focusSearch() { toolbar.focusSearch(); }
    function focusSettings() { toolbar.focusSettings(); }
    function focusDetails() { toolbar.focusDetails(); }
    // Small clay-like accents stay clear of the artwork and pointer hit areas.
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 24
        y: root.toolbarHeight + 5
        spacing: 5
        Repeater {
            model: [Theme.mint, Theme.rose, Theme.butter]
            Rectangle {
                required property color modelData
                width: 5
                height: 5
                radius: 2.5
                color: modelData
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onPressed: root.forceActiveFocus()
    }
    HoverHandler {
        id: waveHover
        blocking: false
        enabled: !root.settingsOpen
        onHoveredChanged: if (!hovered) carousel.cancelHoverPreview()
    }
    Rectangle {
        id: railSurface
        z: 1
        anchors {
            left: parent.left
            right: parent.right
            top: toolbar.bottom
            bottom: parent.bottom
        }
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: Theme.thumbnailRailFadeTop }
            GradientStop { position: 0.36; color: Theme.thumbnailRailFadeMid }
            GradientStop { position: 0.76; color: Theme.thumbnailRailFadeBottom }
            GradientStop { position: 1.0; color: Theme.thumbnailRailFadeBottom }
        }
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 1
            color: Theme.thumbnailRailEdgeGlow
            opacity: 0.48
        }
    }
    GalleryToolbar {
        id: toolbar
        z: 3
        width: parent.width
        height: implicitHeight
        settingsOpen: root.settingsOpen
        message: root.message
        hasErrors: root.hasErrors
        onSettingsRequested: root.settingsRequested()
        onDetailsRequested: origin => root.detailsRequested(origin)
    }
    ThumbnailCarousel {
        id: carousel
        z: 2
        y: root.toolbarHeight
        width: parent.width
        height: implicitHeight
        thumbnailHeight: root.thumbnailHeight
        contentPadding: root.contentPadding
        waveHovered: waveHover.hovered
        wavePointerX: waveHover.point.position.x - carousel.x
        settingsOpen: root.settingsOpen
        images: Gallery.filtered
        selectedId: Gallery.selectedId
        favorites: Preferences.favorites
        active: Picker.shown
        emptyMessage: Gallery.loading ? "正在读取图片库…" : Gallery.error ? "图片库无法读取，请刷新重试" : !Gallery.images.length ? "壁纸目录为空" : "没有匹配的壁纸"
        onSelectionRequested: imageId => Gallery.select(imageId)
        onApplyRequested: Picker.requestApply()
        onHoverPreviewRequested: item => root.hoverPreviewRequested(item)
        onHoverPreviewCleared: root.hoverPreviewCleared()
        onThumbnailDemandChanged: demands => ImageRenderService.updateThumbnailDemand(demands)
        onVisibleSnapshotChanged: snapshot => Picker.visibleThumbnailSnapshot = snapshot
    }
}
