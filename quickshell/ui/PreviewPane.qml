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
    property PreviewSlot hoverPreviewObject: null
    property var pendingHoverItem: null
    property bool pendingHoverRequestIssued: false
    property PreviewSlot pendingHoverPreviewObject: null
    readonly property bool previewing: !!hoverPreviewObject || !!pendingHoverItem
    readonly property PreviewSlot activeSlot: hoverPreviewObject || front
    readonly property string hoverPreviewKind: hoverPreviewObject ? "preview" : ""
    readonly property int hoverPreviewId: hoverPreviewObject && !failed ? hoverPreviewObject.imageId : -1
    readonly property int slotCount: (front ? 1 : 0) + (retiring && retiring !== front ? 1 : 0)
        + (pending ? 1 : 0) + (hoverPreviewObject ? 1 : 0) + (pendingHoverPreviewObject ? 1 : 0)
    property real blend: 1
    signal detailsRequested(Item origin)
    readonly property var inputRegions: {
        const regions = [];
        for (const slot of [activeSlot, retiring]) {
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
    function finishBlend() {
        fade.stop();
        blend = 1;
        // The selected image stays decoded underneath the temporary preview.
        if (retiring !== front)
            release(retiring);
        retiring = null;
    }
    function swapTo(image) {
        finishBlend();
        retiring = activeSlot;
        if (image.isHover)
            hoverPreviewObject = image;
        else
            front = image;
        if (Preferences.motionDuration && retiring) {
            blend = 0;
            fade.start();
        } else {
            finishBlend();
        }
    }
    function loadSelection() {
        ++request;
        release(pending);
        pending = null;
        Picker.previewReadyId = -1;
        Picker.previewError = "";
        failed = !!Gallery.selectedError;
        loading = !!Gallery.selected && !failed;
        if (failed) {
            clearHoverPreview();
            Picker.previewError = Gallery.selectedError;
            return;
        }
        if (!Gallery.selected || !Gallery.selectedPreview)
            return;
        if (front && front.imageId === Gallery.selectedId && front.source.toString() === Gallery.selectedPreview) {
            loading = false;
            Picker.previewReadyId = front.imageId;
            refreshHoverPreview();
            return;
        }
        pending = imageComponent.createObject(root, {
            ticket: request,
            imageId: Gallery.selectedId,
            ratio: Gallery.selected.width / Gallery.selected.height
        });
        pending.source = Gallery.selectedPreview;
    }

    function discardPendingHover() {
        pendingHoverItem = null;
        pendingHoverRequestIssued = false;
        release(pendingHoverPreviewObject);
        pendingHoverPreviewObject = null;
    }
    function cancelStaleHover(candidateId) {
        // Invalidate an old decode as soon as the pointer moves, before the
        // new thumbnail's hover delay elapses. Leave the visible image alone.
        if (pendingHoverItem && pendingHoverItem.id !== candidateId) {
            discardPendingHover();
            Gallery.requestSelected();
        }
    }
    function showHoverPreview(item) {
        if (!item || item.id === Gallery.selectedId || failed || Gallery.loading) {
            clearHoverPreview();
            return;
        }
        if (pendingHoverItem && pendingHoverItem.id === item.id)
            return;
        // A → B → A may return to a visible A before B finishes decoding.
        discardPendingHover();
        if (hoverPreviewId === item.id) {
            Gallery.requestSelected();
            return;
        }
        pendingHoverItem = item;
        refreshHoverPreview();
    }
    function refreshHoverPreview() {
        // The scheduler has one preview demand. Always finish the selected
        // image first so leaving the rail can restore it immediately.
        if (!pendingHoverItem || Picker.previewReadyId !== Gallery.selectedId)
            return;
        const source = ImageRenderService.imageUrl(pendingHoverItem, "preview");
        if (source) {
            if (!pendingHoverPreviewObject) {
                pendingHoverPreviewObject = imageComponent.createObject(root, {
                    imageId: pendingHoverItem.id,
                    ratio: pendingHoverItem.width / pendingHoverItem.height, isHover: true
                });
                pendingHoverPreviewObject.source = source;
            }
            return;
        }
        if (Gallery.imageError(pendingHoverItem, "preview")) {
            clearHoverPreview();
            return;
        }
        if (!pendingHoverRequestIssued) {
            pendingHoverRequestIssued = true;
            Gallery.requestImage(pendingHoverItem, "preview", false, -1);
        }
    }
    function clearHoverPreview() {
        if (!previewing)
            return;
        discardPendingHover();
        if (hoverPreviewObject) {
            finishBlend();
            // Clicking the hovered thumbnail commits its already decoded image.
            if (hoverPreviewObject.imageId === Gallery.selectedId && !Gallery.loading) {
                release(front);
                front = hoverPreviewObject;
                front.isHover = false;
            } else {
                release(hoverPreviewObject);
            }
            hoverPreviewObject = null;
        }
        Gallery.requestSelected();
    }
    function accept(image) {
        if (image !== pending || image.ticket !== request || image.imageId !== Gallery.selectedId)
            return;
        if (image.status === Image.Error) {
            clearHoverPreview();
            loading = false;
            failed = true;
            Picker.previewError = "图片无法加载";
            return;
        }
        if (image.status !== Image.Ready)
            return;
        pending = null;
        swapTo(image);
        loading = false;
        failed = false;
        Picker.previewReadyId = image.imageId;
        refreshHoverPreview();
    }
    function acceptHover(image) {
        if (image !== pendingHoverPreviewObject || !pendingHoverItem || image.imageId !== pendingHoverItem.id)
            return;
        if (image.status === Image.Error) {
            clearHoverPreview();
            return;
        }
        if (image.status !== Image.Ready)
            return;
        pendingHoverPreviewObject = null;
        swapTo(image);
        discardPendingHover();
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
            root.retiring ? root.retiring.opacity : 0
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
        // Keep the old image opaque until the incoming image covers it, then
        // fade its exposed edges when switching between aspect ratios.
        z: slot === root.activeSlot ? 1 : 0
        opacity: slot === root.activeSlot ? Math.min(1, root.blend * 1.5)
            : slot === root.retiring ? Math.min(1, (1 - root.blend) * 3) : 0
        visible: !root.failed && opacity > 0
        Image {
            id: image
            anchors.fill: parent
            asynchronous: true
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
    NumberAnimation {
        id: fade
        target: root
        property: "blend"
        to: 1
        duration: Preferences.motionDuration
        easing.type: Easing.InOutQuad
        onFinished: root.finishBlend()
    }
    Timer {
        id: delayedSpinner
        interval: 200
        running: root.loading
    }
    Rectangle {
        id: statusMessage
        z: 2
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
        function onSelectedChanged() {
            root.clearHoverPreview();
            Qt.callLater(root.loadSelection);
        }
        function onLoadingChanged() { if (Gallery.loading) root.clearHoverPreview(); }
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
