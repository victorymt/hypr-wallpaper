pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

Item {
    id: root
    property PreviewSlot front: null
    property PreviewSlot retiring: null
    property PreviewSlot pending: null
    property int request: 0
    property bool loading: false
    property bool failed: false
    property var hoverItem: null
    property string hoverSource: ""
    property bool hoverReady: false
    property PreviewSlot hoverPreviewObject: null
    property var pendingHoverItem: null
    property string pendingHoverSource: ""
    property bool pendingHoverRequestIssued: false
    property PreviewSlot pendingHoverPreviewObject: null
    property bool frontHiddenForHover: false
    readonly property PreviewSlot activeSlot: root.frontHiddenForHover ? root.hoverPreviewObject : root.front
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
            if (hoverItem || pendingHoverItem)
                clearHoverPreview();
            return;
        }
        if ((hoverItem && hoverItem.id === item.id) ||
                (pendingHoverItem && pendingHoverItem.id === item.id))
            return;
        pendingHoverItem = item;
        release(pendingHoverPreviewObject);
        pendingHoverPreviewObject = null;
        pendingHoverSource = "";
        pendingHoverRequestIssued = false;
        refreshHoverPreview();
    }

    function refreshHoverPreview() {
        if (!pendingHoverItem)
            return;
        const source = ImageRenderService.imageUrl(pendingHoverItem, "preview");
        if (source) {
            pendingHoverSource = source;
            pendingHoverRequestIssued = false;
            if (!pendingHoverPreviewObject) {
                pendingHoverPreviewObject = imageComponent.createObject(root, {
                    ticket: request, imageId: pendingHoverItem.id,
                    ratio: pendingHoverItem.width / pendingHoverItem.height, isHover: true
                });
                pendingHoverPreviewObject.source = source;
            }
            return;
        }
        if (pendingHoverRequestIssued || Gallery.imageError(pendingHoverItem, "preview"))
            return;
        pendingHoverRequestIssued = true;
        Gallery.requestImage(pendingHoverItem, "preview", false, -1);
    }

    function clearHoverPreview() {
        const hadHover = !!hoverItem || !!pendingHoverItem || !!hoverSource || !!pendingHoverSource
            || pendingHoverRequestIssued;
        hoverItem = null;
        release(hoverPreviewObject);
        hoverPreviewObject = null;
        pendingHoverItem = null;
        release(pendingHoverPreviewObject);
        pendingHoverPreviewObject = null;
        hoverSource = "";
        pendingHoverSource = "";
        hoverReady = false;
        pendingHoverRequestIssued = false;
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
        if (image !== pendingHoverPreviewObject || image.status !== Image.Ready || !pendingHoverItem)
            return;
        const previous = hoverPreviewObject;
        hoverPreviewObject = image;
        hoverItem = pendingHoverItem;
        hoverSource = pendingHoverSource;
        pendingHoverPreviewObject = null;
        pendingHoverItem = null;
        pendingHoverSource = "";
        pendingHoverRequestIssued = false;
        frontHiddenForHover = true;
        hoverReady = true;
        image.opacity = 1;
        release(previous);
    }

    Rectangle {
        id: shadowSource
        x: root.activeSlot ? root.activeSlot.x : 0
        y: root.activeSlot ? root.activeSlot.y : 0
        width: root.activeSlot ? root.activeSlot.width : 0
        height: root.activeSlot ? root.activeSlot.height : 0
        radius: root.activeSlot ? root.activeSlot.radius : 0
        color: "#d8080c14"
        visible: false
    }
    MultiEffect {
        z: -1
        source: shadowSource
        anchors.fill: shadowSource
        readonly property real slotOpacity: Math.max(
            root.activeSlot ? root.activeSlot.opacity : 0,
            (!root.frontHiddenForHover && root.retiring) ? root.retiring.opacity : 0
        )
        visible: !root.failed && root.activeSlot !== null && slotOpacity > 0.01
        opacity: slotOpacity
        shadowEnabled: true
        shadowBlur: 0.9
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 10
        shadowColor: "#7002050c"
        autoPaddingEnabled: true
        blurMax: 36
    }

    component PreviewSlot: ClippingRectangle {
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
        border.color: slot.isHover ? Theme.accentBorder : Theme.previewBorderColor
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
        Rectangle {
            visible: slot.isHover
            anchors {
                left: parent.left
                bottom: parent.bottom
                margins: 14
            }
            implicitWidth: hoverLabelRow.implicitWidth + 18
            implicitHeight: 26
            radius: 13
            color: "#b80d121a"
            border.width: 1
            border.color: Theme.border
            Row {
                id: hoverLabelRow
                anchors.centerIn: parent
                spacing: 7
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.accent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "悬停预览"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }
        }
    }

    Component {
        id: imageComponent
        PreviewSlot {}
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
        width: statusContent.implicitWidth + 48
        height: statusContent.implicitHeight + 36
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.border
        visible: root.failed || (root.loading && !delayedSpinner.running)
        Column {
            id: statusContent
            anchors.centerIn: parent
            spacing: 12
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 40
                height: 40
                radius: 20
                color: root.failed ? Theme.errorSoft : Theme.accentSoft
                border.width: 1
                border.color: root.failed ? "#45f87171" : Theme.accentBorder
                Icon {
                    anchors.centerIn: parent
                    name: root.failed ? "CircleAlert" : "LoaderCircle"
                    color: root.failed ? Theme.error : Theme.accent
                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 800
                        loops: Animation.Infinite
                        running: root.loading && Preferences.animations
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.failed ? "图片无法加载" : "正在加载图片"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                color: Theme.text
            }
            AbstractButton {
                id: retryButton
                visible: root.failed
                anchors.horizontalCenter: parent.horizontalCenter
                implicitWidth: 108
                implicitHeight: 34
                text: "刷新重试"
                Accessible.name: text
                activeFocusOnTab: true
                hoverEnabled: true
                onClicked: Gallery.refresh()
                background: Rectangle {
                    radius: 10
                    color: retryButton.down ? Qt.darker(Theme.accent, 1.08) : retryButton.hovered ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                    border.width: retryButton.visualFocus ? 2 : 1
                    border.color: retryButton.visualFocus ? Theme.highlight : "#38ffffff"
                }
                contentItem: Text {
                    text: retryButton.text
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.accentOnFill
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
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
