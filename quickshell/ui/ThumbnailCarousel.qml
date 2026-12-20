pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Item {
    id: root
    property var images: []
    property int selectedId: -1
    property var favorites: []
    property bool active: false
    property bool settingsOpen: false
    property bool waveHovered: false
    property real wavePointerX: 0
    property string emptyMessage: ""
    property int thumbnailHeight: 144
    property int thumbnailSpacing: Preferences.thumbnailSpacing
    property real contentPadding: 16
    property var carouselModel: []
    property int visualIndex: 0
    property bool selectingVisual: false
    property bool adjustingPosition: false
    property bool modelResetPending: false
    property bool snapSelectionPending: false
    property var hoverCandidate: null
    readonly property real thumbnailWidth: Math.max(80, Math.min(thumbnailHeight * 1.6, (Math.max(1, list.width) - thumbnailSpacing * Math.max(0, Preferences.visibleCount - 1)) / Math.max(1, Preferences.visibleCount)))
    readonly property real waveAmplitude: Math.min(42, thumbnailHeight * 0.28)
    readonly property real scalePadding: Math.ceil(thumbnailHeight * (Preferences.centerScale - 1) / 2)
    readonly property real waveHeadroom: waveAmplitude + scalePadding + 12
    readonly property real waveRadius: (thumbnailWidth + thumbnailSpacing) * 3.1
    readonly property real thumbnailStep: thumbnailWidth + thumbnailSpacing
    readonly property real centerInset: Math.max(0, (list.width - thumbnailWidth) / 2)
    // ListView contentX and delegate positions are expressed in content
    // coordinates. The origin can move when delegates are recycled, so every
    // index/position conversion must use the same origin.
    readonly property real listOriginX: list.originX || 0
    readonly property real viewportCenterX: list.contentX + list.width / 2
    readonly property bool waveActive: Preferences.animations && root.waveHovered && !root.settingsOpen
    readonly property int hoverCandidateId: hoverCandidate ? hoverCandidate.id : -1
    readonly property real waveFocusX: waveActive
        ? list.contentX + root.wavePointerX - list.x
        : viewportCenterX
    readonly property real maxTilt: 8
    readonly property int paginationIndex: images.length ? Math.max(0, images.findIndex(item => item.id === selectedId)) : -1
    readonly property int paginationDotIndex: images.length <= 9 || paginationIndex < 0
        ? paginationIndex
        : Math.min(8, Math.floor(paginationIndex * 9 / images.length))
    // Keep the FilmStrip's outer height stable while giving the new arc more
    // headroom. The freed lower padding is used by the rail line and dots.
    implicitHeight: thumbnailHeight + waveHeadroom + Math.max(0, scalePadding - 6)
    signal selectionRequested(int imageId)
    signal applyRequested
    signal thumbnailDemandChanged(var demands)
    signal visibleSnapshotChanged(var snapshot)
    signal hoverPreviewRequested(var item)
    signal hoverPreviewCleared
    function publishSnapshot(snapshot) { visibleSnapshotChanged(snapshot); }
    function rebuildModel() {
        const source = root.images;
        const selectedIndex = Math.max(0, source.findIndex(item => item.id === root.selectedId));
        if (!Preferences.infiniteLoop || source.length < 2) {
            carouselModel = source;
            visualIndex = selectedIndex;
            return;
        }
        const copy = [];
        for (let repeat = 0; repeat < 3; ++repeat)
            source.forEach(item => copy.push(item));
        carouselModel = copy;
        visualIndex = selectedIndex + source.length;
    }

    function stopMotion() {
        adjustingPosition = true;
        snap.stop();
        list.cancelFlick();
        Qt.callLater(() => adjustingPosition = false);
    }

    function beginHoverPreview(item) {
        if (!item || !root.active || root.settingsOpen || list.dragging)
            return;
        if (item.id === root.selectedId) {
            root.cancelHoverPreview();
            return;
        }
        hoverCandidate = item;
        hoverPreviewTimer.restart();
    }

    function endHoverPreview(item) {
        if (hoverCandidate && item && hoverCandidate.id === item.id) {
            hoverCandidate = null;
            hoverPreviewTimer.stop();
        }
    }

    function cancelHoverPreview() {
        hoverCandidate = null;
        hoverPreviewTimer.stop();
        hoverPreviewCleared();
    }

    function scheduleModelReset() {
        modelResetPending = true;
        stopMotion();
        Qt.callLater(resetModel);
    }

    function resetModel() {
        rebuildModel();
        list.forceLayout();
        modelResetPending = false;
        recenter();
        scheduleVisibleRequest();
    }

    function requestVisibleThumbnails() {
        if (!carouselModel.length || !list.width || root.thumbnailWidth <= 0) {
            root.thumbnailDemandChanged([]);
            root.publishSnapshot([]);
            return;
        }
        const step = root.thumbnailStep;
        const origin = root.listOriginX;
        const first = Math.max(0, Math.floor((list.contentX - origin) / step) - 2);
        const last = Math.min(carouselModel.length - 1,
                              Math.ceil((list.contentX + list.width - origin) / step) + 2);
        const center = list.contentX + list.width / 2;
        const requests = [];
        for (let index = first; index <= last; ++index) {
            const item = carouselModel[index];
            if (!item) continue;
            const itemCenter = origin + index * step + root.thumbnailWidth / 2;
            requests.push({item: item, priority: Math.abs(itemCenter - center)});
        }
        root.thumbnailDemandChanged(requests);
        publishVisibleThumbnailState(first, last);
    }

    function publishVisibleThumbnailState(first, last) {
        const snapshot = [];
        const step = root.thumbnailStep;
        const origin = root.listOriginX;
        const visibleFirst = Math.max(0, Math.floor((list.contentX - origin) / step));
        const visibleLast = Math.min(carouselModel.length - 1,
                                     Math.ceil((list.contentX + list.width - origin) / step));
        for (let index = first; index <= last; ++index) {
            const item = carouselModel[index];
            if (!item) continue;
            const delegate = list.itemAtIndex(index);
            snapshot.push({
                id: item.id,
                path: item.path,
                x: origin + index * step - list.contentX,
                width: root.thumbnailWidth,
                inViewport: index >= visibleFirst && index <= visibleLast,
                // ListView returns QQuickItem here; the bound delegate adds
                // thumbnailState at runtime.
                // qmllint disable missing-property
                status: delegate ? delegate["thumbnailState"] : "unloaded"
                // qmllint enable missing-property
            });
        }
        root.publishSnapshot(snapshot);
    }

    function scheduleVisibleRequest() {
        visibleRequestAttempts = 0;
        // Keep sampling the latest viewport during a continuous scroll.
        if (!visibleRequestTimer.running)
            visibleRequestTimer.start();
    }

    function recenter() {
        if (!modelResetPending)
            centerVisual(visualIndex, false);
    }

    function contentMinX() {
        return root.listOriginX;
    }

    function contentMaxX() {
        return Math.max(root.contentMinX(), root.listOriginX + Math.max(0, list.contentWidth - list.width));
    }

    function clampContentX(position) {
        return Math.max(root.contentMinX(), Math.min(root.contentMaxX(), position));
    }

    function centeredVisualIndex(position) {
        if (!carouselModel.length)
            return -1;
        const nearest = Math.round((position + root.centerInset - root.listOriginX) / root.thumbnailStep);
        return Math.max(0, Math.min(carouselModel.length - 1, nearest));
    }

    function focusWeight(distance) {
        const normalized = Math.min(1, distance / Math.max(1, root.waveRadius));
        if (normalized >= 1)
            return 0;
        const edge = 1 - normalized;
        // Compact smoothstep: zero slope at the focus and at the edge.
        return edge * edge * (3 - 2 * edge);
    }

    function paintRailArc(canvas) {
        const context = canvas.getContext("2d");
        context.reset();
        const width = canvas.width;
        const height = canvas.height;
        if (width <= 0 || height <= 0)
            return;
        const startY = height * 0.62;
        const controlY = -height * 0.48;
        const r = Math.round(Theme.accent.r * 255);
        const g = Math.round(Theme.accent.g * 255);
        const b = Math.round(Theme.accent.b * 255);
        const haloGrad = context.createLinearGradient(0, 0, width, 0);
        haloGrad.addColorStop(0.0, `rgba(${r},${g},${b},0)`);
        haloGrad.addColorStop(0.25, `rgba(${r},${g},${b},0.08)`);
        haloGrad.addColorStop(0.5, `rgba(${r},${g},${b},0.22)`);
        haloGrad.addColorStop(0.75, `rgba(${r},${g},${b},0.08)`);
        haloGrad.addColorStop(1.0, `rgba(${r},${g},${b},0)`);
        context.lineCap = "round";
        context.beginPath();
        context.moveTo(0, startY);
        context.quadraticCurveTo(width / 2, controlY, width, startY);
        context.strokeStyle = haloGrad;
        context.lineWidth = 8;
        context.stroke();
        const coreGrad = context.createLinearGradient(0, 0, width, 0);
        coreGrad.addColorStop(0.0, `rgba(${r},${g},${b},0)`);
        coreGrad.addColorStop(0.2, `rgba(${r},${g},${b},0.28)`);
        coreGrad.addColorStop(0.5, `rgba(${r},${g},${b},0.82)`);
        coreGrad.addColorStop(0.8, `rgba(${r},${g},${b},0.28)`);
        coreGrad.addColorStop(1.0, `rgba(${r},${g},${b},0)`);
        context.beginPath();
        context.moveTo(0, startY);
        context.quadraticCurveTo(width / 2, controlY, width, startY);
        context.strokeStyle = coreGrad;
        context.lineWidth = 1.3;
        context.stroke();
    }

    function nearestVisualIndex(logicalIndex) {
        const count = root.images.length;
        if (!Preferences.infiniteLoop || count < 2)
            return logicalIndex;
        const position = snap.running ? snap.to : list.contentX;
        const center = (position + root.centerInset - root.listOriginX) / root.thumbnailStep;
        const copy = Math.max(0, Math.min(2, Math.round((center - logicalIndex) / count)));
        return logicalIndex + copy * count;
    }

    function rebaseLoop(index) {
        const count = root.images.length;
        if (!Preferences.infiniteLoop || count < 2)
            return index;
        const middle = index % count + count;
        // Shift by a whole copy, preserving every thumbnail's viewport position.
        const shiftedX = list.contentX + (middle - index) * root.thumbnailStep;
        if (shiftedX < root.contentMinX() || shiftedX > root.contentMaxX())
            return index;
        list.contentX = shiftedX;
        return middle;
    }

    function targetContentX(index) {
        return root.clampContentX(root.listOriginX + index * root.thumbnailStep - root.centerInset);
    }

    function centerVisual(index, animated) {
        if (!carouselModel.length)
            return;
        const clamped = Math.max(0, Math.min(carouselModel.length - 1, index));
        stopMotion();
        visualIndex = clamped;
        if (animated && Preferences.motionDuration > 0) {
            snap.to = targetContentX(clamped);
            snap.restart();
        } else {
            list.contentX = targetContentX(clamped);
            visualIndex = rebaseLoop(clamped);
        }
    }

    function selectVisual(index, animated) {
        if (!carouselModel.length)
            return;
        const item = carouselModel[Math.max(0, Math.min(carouselModel.length - 1, index))];
        if (!item)
            return;
        const logicalIndex = root.images.findIndex(candidate => candidate.id === item.id);
        const targetIndex = logicalIndex < 0 ? index : nearestVisualIndex(logicalIndex);
        // Gallery's notification must not reposition the already snapping view.
        selectingVisual = true;
        try {
            root.selectionRequested(item.id);
        } finally {
            selectingVisual = false;
        }
        centerVisual(targetIndex, animated);
    }

    function selectThumbnail(index) {
        if (!carouselModel.length)
            return;
        const item = carouselModel[Math.max(0, Math.min(carouselModel.length - 1, index))];
        if (!item)
            return;

        // A mouse click changes the preview without moving the strip. Stop any
        // previous motion first, then restore the exact viewport position after
        // Gallery emits its selection change.
        snapSelectionPending = false;
        stopMotion();
        const position = list.contentX;
        const currentVisual = visualIndex;
        selectingVisual = true;
        try {
            root.selectionRequested(item.id);
        } finally {
            visualIndex = currentVisual;
            list.contentX = position;
            Qt.callLater(() => selectingVisual = false);
        }
    }

    function snapToNearest() {
        if (!carouselModel.length)
            return;
        stopMotion();
        snapSelectionPending = true;
        const index = root.centeredVisualIndex(list.contentX);
        selectVisual(rebaseLoop(index), true);
        if (Preferences.motionDuration <= 0) {
            snapSelectionPending = false;
            root.commitSettledSelection();
        }
    }

    function commitSettledSelection() {
        if (!carouselModel.length)
            return;
        visualIndex = rebaseLoop(visualIndex);
        const index = root.centeredVisualIndex(list.contentX);
        if (index < 0)
            return;
        visualIndex = index;
        const item = carouselModel[index];
        if (!item || item.id === selectedId)
            return;
        selectingVisual = true;
        try {
            root.selectionRequested(item.id);
        } finally {
            selectingVisual = false;
        }
    }

    onThumbnailSpacingChanged: {
        Qt.callLater(recenter);
        scheduleVisibleRequest();
    }
    onThumbnailWidthChanged: {
        Qt.callLater(recenter);
        scheduleVisibleRequest();
    }
    onImagesChanged: {
        root.cancelHoverPreview();
        scheduleModelReset();
    }
    onActiveChanged: if (!active) root.cancelHoverPreview()
    onSettingsOpenChanged: if (settingsOpen) root.cancelHoverPreview()
    onSelectedIdChanged: {
        root.cancelHoverPreview();
        if (selectingVisual || modelResetPending) return;
        snapSelectionPending = false;
        const index = images.findIndex(item => item.id === selectedId);
        if (index >= 0) centerVisual(nearestVisualIndex(index), true);
    }
    Connections {
        target: Preferences
        function onInfiniteLoopChanged() { root.scheduleModelReset(); }
    }
    Connections {
        target: Theme
        function onAccentChanged() { railArc.requestPaint(); }
    }
    Component.onCompleted: {
        scheduleModelReset();
        scheduleVisibleRequest();
    }

    // ListView can report zero-sized delegates while the first model is incubating.
    // Retry a few times after a layout change, then let contentX changes drive
    // subsequent demand snapshots. This avoids a permanent polling loop.
    property int visibleRequestAttempts: 0
    Timer {
        id: visibleRequestTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (!root.active || !root.images.length) return;
            root.requestVisibleThumbnails();
            if (++root.visibleRequestAttempts < 3)
                restart();
        }
    }

    Canvas {
        id: railArc
        z: 0
        anchors.left: list.left
        anchors.right: list.right
        anchors.bottom: paginationDots.top
        height: 28
        onPaint: root.paintRailArc(railArc)
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    ListView {
        id: list
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            topMargin: 0
            leftMargin: root.contentPadding
            rightMargin: root.contentPadding
            bottom: parent.bottom
        }
        orientation: ListView.Horizontal
        spacing: root.thumbnailSpacing
        clip: true
        reuseItems: true
        cacheBuffer: Math.max(0, width / 2)
        boundsBehavior: Preferences.infiniteLoop ? Flickable.StopAtBounds : Flickable.DragOverBounds
        maximumFlickVelocity: 1200 + 1400 * Preferences.dragSensitivity
        flickDeceleration: Math.max(400, 1800 - Preferences.inertia * 900)
        model: root.carouselModel
        currentIndex: root.visualIndex
        // contentX is owned by our snap animation, not ListView's highlight.
        highlightFollowsCurrentItem: false
        onMovementEnded: {
            if (!root.adjustingPosition && !root.modelResetPending)
                root.snapToNearest();
        }
        onDraggingChanged: {
            if (dragging) {
                root.snapSelectionPending = false;
                snap.stop();
                root.cancelHoverPreview();
            } else if (root.hoverCandidate) {
                hoverPreviewTimer.restart();
            }
        }
        onWidthChanged: {
            Qt.callLater(root.recenter);
            root.scheduleVisibleRequest();
        }
        onContentXChanged: root.scheduleVisibleRequest()

        delegate: ThumbnailCard {
            id: thumb
            required property var modelData
            required property int index
            item: modelData
            width: root.thumbnailWidth
            height: list.height
            topPadding: root.waveHeadroom
            bottomPadding: Math.max(0, root.scalePadding - 6)
            artworkHeight: root.thumbnailHeight
            selected: root.selectedId === modelData.id
            favorite: root.favorites.includes(modelData.path)
            imageUrl: ImageRenderService.imageUrl(modelData, "thumb")
            imageError: ImageRenderService.imageError(modelData, "thumb")
            animations: Preferences.animations
            motionDuration: Preferences.motionDuration
            readonly property real focusDistance: Math.abs((x + width / 2) - root.waveFocusX)
            readonly property real focusWeight: root.focusWeight(focusDistance)
            readonly property real signedDistance: ((x + width / 2) - root.waveFocusX) / Math.max(1, root.waveRadius)
            scaleValue: 0.86 + (Preferences.centerScale - 0.86) * focusWeight
            waveWeight: focusWeight
            waveOffset: -root.waveAmplitude * focusWeight
            rotationAngle: Math.max(-root.maxTilt, Math.min(root.maxTilt, signedDistance * root.maxTilt))
            visualOpacity: Math.max(selected ? 0.96 : 0, 0.44 + 0.56 * focusWeight)
            visualBlur: Math.min(0.34, (1 - focusWeight) * 0.34)
            edgeWeight: 1 - focusWeight
            depthValue: 10 + focusWeight * 100 - focusDistance / 1000
            onHoveredChanged: hovered ? root.beginHoverPreview(modelData) : root.endHoverPreview(modelData)
            onDecoded: Qt.callLater(root.requestVisibleThumbnails)
            onPressed: {
                root.snapSelectionPending = false;
                root.stopMotion();
                hoverPreviewTimer.stop();
            }
            onClicked: {
                root.forceActiveFocus();
                root.selectThumbnail(index);
                root.cancelHoverPreview();
            }
            onApplyRequested: root.applyRequested()
        }
        WheelHandler {
            target: null
            onWheel: event => {
                root.snapSelectionPending = false;
                root.stopMotion();
                const pixels = Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) ? event.pixelDelta.x : event.pixelDelta.y;
                const angle = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y;
                list.contentX = root.clampContentX(list.contentX - (pixels || angle / 2) * Preferences.dragSensitivity);
                event.accepted = true;
            }
        }
    }
    Timer {
        id: hoverPreviewTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.hoverCandidate && root.active && !root.settingsOpen && !list.dragging)
                root.hoverPreviewRequested(root.hoverCandidate);
        }
    }
    SpringAnimation {
        id: snap
        target: list
        property: "contentX"
        duration: Preferences.motionDuration
        spring: 2 + Preferences.snapStrength * 8
        damping: 0.12 + (1 - Preferences.snapStrength) * 0.5
        epsilon: 0.25
        // velocity is a speed limit, not an initial flick velocity.
        velocity: 0
        onFinished: {
            if (root.snapSelectionPending) {
                root.snapSelectionPending = false;
                root.commitSettledSelection();
            } else {
                root.visualIndex = root.rebaseLoop(root.visualIndex);
            }
        }
    }
    Text {
        anchors.centerIn: list
        visible: root.images.length === 0
        text: root.emptyMessage
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 13
    }
    Row {
        id: paginationDots
        z: 3
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        spacing: 6
        visible: root.images.length > 1
        Repeater {
            model: Math.min(9, root.images.length)
            Rectangle {
                required property int index
                width: index === root.paginationDotIndex ? 18 : 5
                height: 5
                radius: 2.5
                color: index === root.paginationDotIndex ? Theme.thumbnailRailDotActive : Theme.thumbnailRailDot
                opacity: index === root.paginationDotIndex ? 1 : 0.65
                Behavior on width {
                    NumberAnimation {
                        duration: Preferences.animations ? 160 : 0
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Preferences.animations ? 160 : 0
                    }
                }
            }
        }
    }
}
