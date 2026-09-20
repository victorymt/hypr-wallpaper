pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell.Widgets
import qs.services
import qs.components

Item {
    id: root
    property ClippingRectangle front: null
    property ClippingRectangle retiring: null
    property ClippingRectangle pending: null
    property int request: 0
    property bool loading: false
    property bool failed: false
    property var hoverItem: null
    property string hoverSource: ""
    property bool hoverReady: false
    property bool hoverRequestIssued: false
    property Item hoverPreviewObject: null
    property bool frontHiddenForHover: false
    readonly property string hoverPreviewKind: hoverSource ? "preview" : ""
    readonly property int hoverPreviewId: hoverReady && !failed && hoverItem ? hoverItem.id : -1
    signal detailsRequested(Item origin)
    readonly property var inputRegions: {
        const regions = [];
        for (const slot of [front, retiring]) {
            if (slot && slot.visible && slot.opacity > 0)
                regions.push({x: slot.x, y: slot.y, width: slot.width, height: slot.height, radius: slot.radius});
        }
        if (statusMessage.visible)
            regions.push({x: statusMessage.x, y: statusMessage.y, width: statusMessage.width, height: statusMessage.height, radius: statusMessage.radius});
        return regions;
    }

    function release(image) {
        if (!image)
            return;
        image.source = "";
        try {
            image.destroy();
        } catch (_) {}
    }
    function loadSelection() {
        ++request;
        release(pending);
        pending = null;
        Picker.previewReadyId = -1;
        Picker.previewError = "";
        failed = !!Gallery.selectedError;
        loading = !!Gallery.selected && !failed;
        if (failed) { Picker.previewError = Gallery.selectedError; return; }
        if (!Gallery.selected || !Gallery.selectedPreview)
            return;
        pending = imageComponent.createObject(root, {
            ticket: request,
            imageId: Gallery.selectedId,
            ratio: Gallery.selected.width / Gallery.selected.height
        });
        pending.source = Gallery.selectedPreview;
    }

    function showHoverPreview(item) {
        if (!item || item.id === Gallery.selectedId) {
            if (hoverItem)
                clearHoverPreview();
            return;
        }
        hoverItem = item;
        frontHiddenForHover = false;
        release(hoverPreviewObject);
        hoverPreviewObject = null;
        hoverSource = "";
        hoverReady = false;
        hoverRequestIssued = false;
        refreshHoverPreview();
    }

    function refreshHoverPreview() {
        if (!hoverItem)
            return;
        const source = ImageRenderService.imageUrl(hoverItem, "preview");
        if (source) {
            hoverSource = source;
            hoverRequestIssued = false;
            if (!hoverPreviewObject) {
                hoverPreviewObject = imageComponent.createObject(root, {
                    ticket: request, imageId: hoverItem.id,
                    ratio: hoverItem.width / hoverItem.height, isHover: true
                });
                hoverPreviewObject.source = source;
            }
            return;
        }
        if (hoverRequestIssued || Gallery.imageError(hoverItem, "preview"))
            return;
        hoverRequestIssued = true;
        Gallery.requestImage(hoverItem, "preview", false, -1);
    }

    function clearHoverPreview() {
        const hadHover = !!hoverItem || !!hoverSource || hoverRequestIssued;
        hoverItem = null;
        release(hoverPreviewObject);
        hoverPreviewObject = null;
        hoverSource = "";
        hoverReady = false;
        hoverRequestIssued = false;
        frontHiddenForHover = false;
        if (hadHover)
            Gallery.requestSelected();
    }
    function accept(image) {
        if (image !== pending || image.ticket !== request)
            return;
        if (image.status === Image.Error) {
            loading = false;
            failed = true;
            Picker.previewError = "图片无法加载";
            return;
        }
        if (image.status !== Image.Ready)
            return;
        // Keep the visible image alive until the replacement has decoded.
        cleanup.stop();
        release(retiring);
        retiring = front;
        front = pending;
        pending = null;
        front.opacity = 1;
        if (retiring)
            retiring.opacity = 0;
        loading = false;
        failed = false;
        Picker.previewReadyId = image.imageId;
        cleanup.restart();
    }

    function acceptHover(image) {
        if (image !== hoverPreviewObject || image.status !== Image.Ready || !hoverItem)
            return;
        frontHiddenForHover = true;
        hoverReady = true;
        image.opacity = 1;
    }

    Component {
        id: imageComponent
        ClippingRectangle {
            id: slot
            property int ticket: 0
            property int imageId: -1
            property real ratio: 1
            property bool isHover: false
            property alias source: image.source
            readonly property int status: image.status
            onStatusChanged: slot.isHover ? root.acceptHover(slot) : root.accept(slot)
            anchors.centerIn: parent
            width: Math.min(root.width, root.height * ratio)
            height: width / ratio
            radius: Math.min(Preferences.previewRadius, width / 2, height / 2)
            color: "transparent"
            border.width: Preferences.previewBorder ? Preferences.previewBorderWidth : 0
            border.color: Theme.highlight
            contentUnderBorder: true
            contentInsideBorder: false
            opacity: 0
            visible: !root.failed && (slot.isHover || !root.frontHiddenForHover)
            Behavior on opacity {
                NumberAnimation {
                    duration: Preferences.motionDuration
                    easing.type: Easing.OutCubic
                }
            }
            Image {
                id: image
                anchors.fill: parent
                asynchronous: !slot.isHover
                cache: false
                retainWhileLoading: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(1920, 1440)
            }
        }
    }
    Timer {
        id: cleanup
        interval: Math.max(1, Preferences.motionDuration + 20)
        onTriggered: {
            root.release(root.retiring);
            root.retiring = null;
        }
    }
    Timer {
        id: delayedSpinner
        interval: 200
        running: root.loading
    }
    Rectangle {
        id: statusMessage
        anchors.centerIn: parent
        width: statusContent.implicitWidth + 40
        height: statusContent.implicitHeight + 32
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.highlight
        visible: root.failed || (root.loading && !delayedSpinner.running)
        Column {
            id: statusContent
            anchors.centerIn: parent
            spacing: 10
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.failed ? "CircleAlert" : "LoaderCircle"
            color: root.failed ? Theme.error : Theme.accentInk
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 800
                loops: Animation.Infinite
                running: root.loading && Preferences.animations
            }
        }
        Text {
            text: root.failed ? "图片无法加载" : "正在加载图片"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            color: Theme.text
        }
            AbstractButton {
                id: retryButton
                visible: root.failed
                anchors.horizontalCenter: parent.horizontalCenter
                implicitWidth: 90
                implicitHeight: 32
                text: "刷新重试"
                Accessible.name: text
                activeFocusOnTab: true
                onClicked: Gallery.refresh()
                background: Rectangle {
                    radius: Theme.buttonRadius
                    color: Theme.accent
                    border.width: retryButton.visualFocus ? 2 : 0
                    border.color: Theme.accentInk
                }
                contentItem: Text {
                    text: retryButton.text
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.text
                    font.family: Theme.fontFamily
                }
            }
            ActionButton {
                id: detailsButton
                objectName: "previewDetails"
                visible: root.failed
                anchors.horizontalCenter: parent.horizontalCenter
                text: "问题详情"
                onClicked: root.detailsRequested(detailsButton)
            }
        }
    }
    Connections {
        target: Gallery
        function onSelectedChanged() { Qt.callLater(root.loadSelection); }
        function onSelectedPreviewChanged() { Qt.callLater(root.loadSelection); }
        function onSelectedErrorChanged() { Qt.callLater(root.loadSelection); }
    }
    Connections {
        target: ImageRenderService
        function onRevisionChanged() { Qt.callLater(root.refreshHoverPreview); }
    }
    Component.onCompleted: loadSelection()
    Component.onDestruction: {
        Picker.previewReadyId = -1;
        Picker.previewError = "";
    }
}
