pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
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
    signal applyRequested
    readonly property bool searchHasFocus: toolbar.searchHasFocus
    readonly property real cornerRadius: Theme.panelRadius
    readonly property real contentPadding: width < 650 ? 12 : 16
    readonly property int toolbarHeight: toolbar.implicitHeight
    readonly property int hoverCandidateId: carousel.hoverCandidateId
    readonly property string message: errorMessage || Picker.toast
    height: toolbarHeight + carousel.implicitHeight
    color: "transparent"
    radius: cornerRadius
    function cancelHoverPreview() { carousel.cancelHoverPreview(); }
    function focusSearch() { toolbar.focusSearch(); }
    function focusSettings() { toolbar.focusSettings(); }
    function focusDetails() { toolbar.focusDetails(); }

    MouseArea {
        anchors.fill: parent
        onPressed: root.forceActiveFocus()
    }
    ClippingRectangle {
        id: dockShell
        z: 0
        anchors.fill: parent
        radius: root.cornerRadius
        color: Theme.panel
        border.width: 1
        border.color: Theme.border
        contentUnderBorder: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Theme.panelTop }
                GradientStop { position: 0.42; color: Theme.panel }
                GradientStop { position: 1.0; color: Theme.panelBottom }
            }
        }
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: 1
            color: Theme.highlight
            opacity: 0.7
        }
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: root.toolbarHeight
            color: "#0bffffff"
            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 1
                color: Theme.borderSubtle
            }
        }
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 2
            opacity: 0.65
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Theme.thumbnailRailEdgeGlow }
                GradientStop { position: 1.0; color: "transparent" }
            }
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
        HoverHandler {
            id: waveHover
            blocking: false
            enabled: !root.settingsOpen
            onHoveredChanged: if (!hovered) carousel.cancelHoverPreview()
        }
        waveHovered: waveHover.hovered
        wavePointerX: waveHover.point.position.x
        settingsOpen: root.settingsOpen
        images: Gallery.filtered
        selectedId: Gallery.selectedId
        favorites: Preferences.favorites
        active: Picker.shown
        emptyMessage: Gallery.loading ? "正在读取图片库…" : Gallery.error ? "图片库无法读取，请刷新重试" : !Gallery.images.length ? "壁纸目录为空" : "没有匹配的壁纸"
        onSelectionRequested: imageId => Gallery.select(imageId)
        onApplyRequested: root.applyRequested()
        onHoverPreviewRequested: item => root.hoverPreviewRequested(item)
        onHoverPreviewCleared: root.hoverPreviewCleared()
        onThumbnailDemandChanged: demands => ImageRenderService.updateThumbnailDemand(demands)
        onVisibleSnapshotChanged: snapshot => Picker.visibleThumbnailSnapshot = snapshot
    }
}
