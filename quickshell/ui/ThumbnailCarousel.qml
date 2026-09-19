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
    readonly property real waveAmplitude: Math.min(28, thumbnailHeight * 0.18)
    readonly property real scalePadding: Math.ceil(thumbnailHeight * (Preferences.centerScale - 1) / 2)
    readonly property real waveHeadroom: waveAmplitude + scalePadding + 8
    readonly property real waveRadius: (thumbnailWidth + thumbnailSpacing) * 2.4
    readonly property real thumbnailStep: thumbnailWidth + thumbnailSpacing
    readonly property real centerInset: Math.max(0, (list.width - thumbnailWidth) / 2)
    // ListView contentX and delegate positions are expressed in content
    // coordinates. The origin can move when delegates are recycled, so every
    // index/position conversion must use the same origin.
    readonly property real listOriginX: list.originX || 0
    readonly property real viewportCenterX: list.contentX + list.width / 2
    readonly property bool waveActive: Preferences.animations && waveHover.hovered && waveHover.enabled
    readonly property int hoverCandidateId: hoverCandidate ? hoverCandidate.id : -1
    readonly property real waveFocusX: waveActive
        ? list.contentX + waveHover.point.position.x - list.x
        : viewportCenterX
    implicitHeight: thumbnailHeight + waveHeadroom + scalePadding + 12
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
            hoverCandidate = null;
            hoverPreviewTimer.stop();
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
        visibleRequestTimer.restart();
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
        if (hoverCandidate)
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
        interval: 120
        repeat: false
        onTriggered: {
            if (!root.active || !root.images.length) return;
            root.requestVisibleThumbnails();
            if (++root.visibleRequestAttempts < 3)
                restart();
        }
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
            bottomPadding: root.scalePadding + 12
            artworkHeight: root.thumbnailHeight
            selected: root.selectedId === modelData.id
            favorite: root.favorites.includes(modelData.path)
            imageUrl: ImageRenderService.imageUrl(modelData, "thumb")
            imageError: ImageRenderService.imageError(modelData, "thumb")
            animations: Preferences.animations
            motionDuration: Preferences.motionDuration
            readonly property real focusDistance: Math.abs((x + width / 2) - root.waveFocusX)
            readonly property real focusWeight: root.focusWeight(focusDistance)
            scaleValue: 1 + (Preferences.centerScale - 1) * focusWeight
            waveWeight: root.waveActive ? focusWeight : 0
            waveOffset: -root.waveAmplitude * waveWeight
            onHoveredChanged: hovered ? root.beginHoverPreview(modelData) : root.endHoverPreview(modelData)
            onDecoded: Qt.callLater(root.requestVisibleThumbnails)
            onPressed: {
                root.snapSelectionPending = false;
                root.stopMotion();
                root.cancelHoverPreview();
            }
            onClicked: {
                root.forceActiveFocus();
                root.selectThumbnail(index);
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
    // Observe the common ancestor, so a sibling hover surface cannot obscure
    // the thumbnail buttons. Coordinates stay outside the scrolling content.
    HoverHandler {
        id: waveHover
        blocking: false
        enabled: !root.settingsOpen
        onHoveredChanged: if (!hovered) root.cancelHoverPreview()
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
}
