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
    readonly property real thumbnailWidth: Math.max(80, Math.min(thumbnailHeight * 1.6, (Math.max(1, list.width) - thumbnailSpacing * Math.max(0, Preferences.visibleCount - 1)) / Math.max(1, Preferences.visibleCount)))
    readonly property real waveAmplitude: Math.min(40, thumbnailHeight * 0.26)
    readonly property real scalePadding: Math.ceil(thumbnailHeight * (Preferences.centerScale - 1) / 2)
    readonly property real waveHeadroom: waveAmplitude + scalePadding + 8
    readonly property real waveRadius: (thumbnailWidth + thumbnailSpacing) * 2.5
    implicitHeight: thumbnailHeight + waveHeadroom + scalePadding + 12
    signal selectionRequested(int imageId)
    signal applyRequested
    signal thumbnailDemandChanged(var demands)
    signal visibleSnapshotChanged(var snapshot)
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
        const step = root.thumbnailWidth + root.thumbnailSpacing;
        const origin = list.originX || 0;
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
        const step = root.thumbnailWidth + root.thumbnailSpacing;
        const origin = list.originX || 0;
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

    function nearestVisualIndex(logicalIndex) {
        const count = root.images.length;
        if (!Preferences.infiniteLoop || count < 2)
            return logicalIndex;
        const position = snap.running ? snap.to : list.contentX;
        const center = (position + (list.width - thumbnailWidth) / 2) / (thumbnailWidth + thumbnailSpacing);
        const copy = Math.max(0, Math.min(2, Math.round((center - logicalIndex) / count)));
        return logicalIndex + copy * count;
    }

    function rebaseLoop(index) {
        const count = root.images.length;
        if (!Preferences.infiniteLoop || count < 2)
            return index;
        const middle = index % count + count;
        // Shift by a whole copy, preserving every thumbnail's viewport position.
        const shiftedX = list.contentX + (middle - index) * (thumbnailWidth + thumbnailSpacing);
        if (shiftedX < 0 || shiftedX > Math.max(0, list.contentWidth - list.width))
            return index;
        list.contentX = shiftedX;
        return middle;
    }

    function targetContentX(index) {
        const step = root.thumbnailWidth + root.thumbnailSpacing;
        return Math.max(0, Math.min(Math.max(0, list.contentWidth - list.width), index * step - (list.width - root.thumbnailWidth) / 2));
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
        const step = root.thumbnailWidth + root.thumbnailSpacing;
        const nearest = Math.round((list.contentX + (list.width - root.thumbnailWidth) / 2) / step);
        const index = Math.max(0, Math.min(carouselModel.length - 1, nearest));
        selectVisual(rebaseLoop(index), true);
    }

    onThumbnailSpacingChanged: {
        Qt.callLater(recenter);
        scheduleVisibleRequest();
    }
    onThumbnailWidthChanged: {
        Qt.callLater(recenter);
        scheduleVisibleRequest();
    }
    onImagesChanged: scheduleModelReset()
    onSelectedIdChanged: {
        if (selectingVisual || modelResetPending) return;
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
        onDraggingChanged: { if (dragging) snap.stop(); }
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
            readonly property real distance: Math.abs((x + width / 2) - (list.contentX + list.width / 2))
            readonly property real distanceRatio: Math.min(1, distance / Math.max(1, list.width / 2))
            scaleValue: 1 + (Preferences.centerScale - 1) * (1 - distanceRatio)
            readonly property real pointerDistance: Math.abs(x + width / 2 - list.contentX - waveHover.point.position.x)
            waveWeight: waveHover.hovered && waveHover.enabled
                ? (1 + Math.cos(Math.min(1, pointerDistance / root.waveRadius) * Math.PI)) / 2 : 0
            waveOffset: -root.waveAmplitude * waveWeight
            onDecoded: Qt.callLater(root.requestVisibleThumbnails)
            onPressed: root.stopMotion()
            onClicked: {
                root.forceActiveFocus();
                root.selectThumbnail(index);
            }
            onApplyRequested: root.applyRequested()
        }
        WheelHandler {
            target: null
            onWheel: event => {
                root.stopMotion();
                const pixels = Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) ? event.pixelDelta.x : event.pixelDelta.y;
                const angle = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y;
                list.contentX = Math.max(0, Math.min(Math.max(0, list.contentWidth - list.width), list.contentX - (pixels || angle / 2) * Preferences.dragSensitivity));
                event.accepted = true;
            }
        }
    }
    // ListView reparents its children into the scrolling contentItem. Keep the
    // hover surface outside it so pointer coordinates stay in the viewport.
    Item {
        x: list.x
        y: list.y
        width: list.width
        height: list.height
        HoverHandler {
            id: waveHover
            blocking: false
            enabled: Preferences.animations && !root.settingsOpen && !list.dragging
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
        onFinished: root.visualIndex = root.rebaseLoop(root.visualIndex)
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
