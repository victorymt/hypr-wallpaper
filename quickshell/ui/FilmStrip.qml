pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.components

Rectangle {
    id: root
    property int thumbnailHeight: Preferences.thumbnailHeight
    property int thumbnailSpacing: Preferences.thumbnailSpacing
    property var carouselModel: []
    property int visualIndex: 0
    property bool selectingVisual: false
    property bool adjustingPosition: false
    property bool modelResetPending: false
    readonly property real thumbnailWidth: Math.max(80, Math.min(thumbnailHeight * 1.6, (Math.max(1, list.width) - thumbnailSpacing * Math.max(0, Preferences.visibleCount - 1)) / Math.max(1, Preferences.visibleCount)))
    property bool settingsOpen: false
    signal settingsRequested
    readonly property bool searchHasFocus: search.activeFocus
    readonly property bool compact: width < 650
    readonly property bool stacked: width < 1200
    readonly property real cornerRadius: Theme.panelRadius
    readonly property real contentPadding: compact ? 12 : 16
    readonly property int toolbarHeight: stacked ? 112 : 64
    readonly property string message: ApplyService.error || Gallery.error || Preferences.saveError || Picker.toast
    readonly property real waveAmplitude: Math.min(40, thumbnailHeight * 0.26)
    readonly property real scalePadding: Math.ceil(thumbnailHeight * (Preferences.centerScale - 1) / 2)
    readonly property real waveHeadroom: waveAmplitude + scalePadding + 8
    readonly property real waveRadius: (thumbnailWidth + thumbnailSpacing) * 2.5
    height: thumbnailHeight + toolbarHeight + waveHeadroom + scalePadding + 12
    color: Theme.panel
    radius: cornerRadius
    border.width: 1
    border.color: Theme.highlight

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

    function focusSearch() {
        search.forceActiveFocus();
    }
    function focusSettings() {
        settingsButton.forceActiveFocus();
    }

    function rebuildModel() {
        const source = Gallery.filtered;
        const selectedIndex = Math.max(0, source.findIndex(item => item.id === Gallery.selectedId));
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
            ImageRenderService.updateThumbnailDemand([]);
            Picker.visibleThumbnailSnapshot = [];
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
        ImageRenderService.updateThumbnailDemand(requests);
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
                inViewport: index >= visibleFirst && index <= visibleLast,
                // ListView returns QQuickItem here; the bound delegate adds
                // thumbnailState at runtime.
                // qmllint disable missing-property
                status: delegate ? delegate["thumbnailState"] : "unloaded"
                // qmllint enable missing-property
            });
        }
        Picker.visibleThumbnailSnapshot = snapshot;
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
        const count = Gallery.filtered.length;
        if (!Preferences.infiniteLoop || count < 2)
            return logicalIndex;
        const position = snap.running ? snap.to : list.contentX;
        const center = (position + (list.width - thumbnailWidth) / 2) / (thumbnailWidth + thumbnailSpacing);
        const copy = Math.max(0, Math.min(2, Math.round((center - logicalIndex) / count)));
        return logicalIndex + copy * count;
    }

    function rebaseLoop(index) {
        const count = Gallery.filtered.length;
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
        const logicalIndex = Gallery.filtered.findIndex(candidate => candidate.id === item.id);
        const targetIndex = logicalIndex < 0 ? index : nearestVisualIndex(logicalIndex);
        // Gallery's notification must not reposition the already snapping view.
        selectingVisual = true;
        try {
            Gallery.select(item.id);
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
            Gallery.select(item.id);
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
    Connections {
        target: Gallery
        function onFilteredChanged() { root.scheduleModelReset(); }
        function onSelectedIdChanged() {
            if (root.selectingVisual || root.modelResetPending)
                return;
            const index = Gallery.filtered.findIndex(item => item.id === Gallery.selectedId);
            if (index < 0) return;
            root.centerVisual(root.nearestVisualIndex(index), true);
        }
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
            if (!Picker.shown || !Gallery.filtered.length) return;
            root.requestVisibleThumbnails();
            if (++root.visibleRequestAttempts < 3)
                restart();
        }
    }

    MouseArea {
        anchors.fill: parent
        onPressed: root.forceActiveFocus()
    }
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
            radius: Theme.buttonRadius
            color: Theme.butter
            rotation: -6
            Icon {
                anchors.centerIn: parent
                name: "Images"
                color: Theme.text
                rotation: 6
                implicitWidth: 20
                implicitHeight: 20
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
                    spacing: 8
                    anchors.centerIn: parent
                    Text {
                        text: all.text
                        color: Gallery.favoritesOnly ? Theme.muted : Theme.text
                        font.family: Theme.fontFamily
                        font.weight: Font.DemiBold
                        font.pixelSize: 12
                    }
                    Text {
                        visible: !root.compact
                        text: Gallery.images.length
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            background: Rectangle {
                color: !Gallery.favoritesOnly ? Theme.accent : all.hovered ? Theme.surfaceHover : "transparent"
                radius: Theme.buttonRadius
                border.width: all.visualFocus ? 2 : 0
                border.color: Theme.accentInk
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
            color: Theme.border
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: root.compact ? 72 : 120
            implicitHeight: 36
            radius: Theme.buttonRadius
            color: Theme.surface
            border.width: 1
            border.color: search.activeFocus ? Theme.accentInk : Theme.border
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 8
                Icon {
                name: "Search"
                implicitWidth: 15
                implicitHeight: 15
                color: search.activeFocus ? Theme.accentInk : Theme.muted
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
                placeholderTextColor: Theme.muted
                selectionColor: Theme.accent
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
            implicitWidth: 62
            implicitHeight: 28
            radius: 14
            color: Theme.surfaceHover
            Text {
                anchors.centerIn: parent
                text: String(Gallery.currentIndex + 1).padStart(2, "0") + " / " + String(Gallery.filtered.length).padStart(2, "0")
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 11
            }
        }
        Rectangle {
            visible: !root.compact
            implicitWidth: 1
            implicitHeight: 16
            color: Theme.border
            Layout.leftMargin: 8
            Layout.rightMargin: 8
        }
        IconButton {
            text: "刷新图片库"
            iconName: "RotateCcw"
            activeFocusOnTab: false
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
            spacing: 5
            Text {
                Layout.fillWidth: true
                text: Gallery.selected?.name ?? "没有找到图片"
                color: Theme.text
                font.family: Theme.fontFamily
                font.weight: Font.DemiBold
                font.pixelSize: 12
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: root.message || (Gallery.selected ? Gallery.selected.width + " × " + Gallery.selected.height + " · " + Gallery.selected.name.split(".").pop().toUpperCase() : "")
                color: ApplyService.error || Gallery.error || Preferences.saveError ? Theme.error : root.message ? Theme.accentInk : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 11
                elide: Text.ElideRight
            }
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
            text: Gallery.favorite(Gallery.selected) ? "取消收藏" : "收藏图片"
            iconName: "Heart"
            enabled: !Gallery.empty
            highlighted: Gallery.favorite(Gallery.selected)
            onClicked: Preferences.toggleFavorite(Gallery.selected.path)
        }
        ActionButton {
            implicitWidth: root.compact ? 100 : 130
            text: ApplyService.busy ? "正在应用" : "应用壁纸"
            busy: ApplyService.busy
            enabled: Picker.canApply
            onClicked: Picker.requestApply()
        }
        IconButton {
            id: settingsButton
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
    ListView {
        id: list
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            topMargin: root.toolbarHeight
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

        delegate: AbstractButton {
            id: thumb
            required property var modelData
            required property int index
            width: root.thumbnailWidth
            height: list.height
            padding: 0
            topPadding: root.waveHeadroom
            bottomPadding: root.scalePadding + 12
            property bool selected: Gallery.selectedId === modelData.id
            readonly property string thumbnailState: thumbnailImage.status === Image.Ready ? "ready"
                : thumbnailImage.status === Image.Error ? "error" : "loading"
            Connections {
                target: thumbnailImage
                function onStatusChanged() { Qt.callLater(root.requestVisibleThumbnails); }
            }
            readonly property real distance: Math.abs((x + width / 2) - (list.contentX + list.width / 2))
            readonly property real distanceRatio: Math.min(1, distance / Math.max(1, list.width / 2))
            readonly property real scaleValue: 1 + (Preferences.centerScale - 1) * (1 - distanceRatio)
            readonly property real pointerDistance: Math.abs(x + width / 2 - list.contentX - waveHover.point.position.x)
            readonly property real waveWeight: waveHover.hovered && waveHover.enabled
                ? (1 + Math.cos(Math.min(1, pointerDistance / root.waveRadius) * Math.PI)) / 2 : 0
            readonly property real waveOffset: -root.waveAmplitude * waveWeight
            z: scaleValue + waveWeight
            hoverEnabled: true
            activeFocusOnTab: false
            Accessible.name: modelData.name
            Accessible.role: Accessible.ListItem
            Accessible.selected: selected
            onPressed: root.stopMotion()
            onClicked: {
                root.forceActiveFocus();
                root.selectThumbnail(index);
            }
            Keys.onReturnPressed: Picker.requestApply()
            Keys.onEnterPressed: Picker.requestApply()
            contentItem: ClippingRectangle {
                radius: Theme.thumbnailRadius
                color: Theme.thumbnail
                clip: true
                // Only the artwork moves; the button's hit area stays stable.
                transform: [
                    Scale {
                        origin.x: thumb.width / 2
                        origin.y: root.thumbnailHeight / 2
                        xScale: thumb.scaleValue
                        yScale: thumb.scaleValue
                    },
                    Translate {
                        y: thumb.waveOffset
                        Behavior on y {
                            NumberAnimation {
                                duration: Preferences.animations ? Math.min(180, Preferences.motionDuration) : 0
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                ]
                Rectangle {
                    id: thumbnailPlaceholder
                    anchors.fill: parent
                    visible: !thumbnailImage.visible
                    color: Gallery.imageError(thumb.modelData, "thumb") ? Theme.surfaceHover : Theme.thumbnail
                    opacity: 0.92
                    Icon {
                        anchors.centerIn: parent
                        name: Gallery.imageError(thumb.modelData, "thumb") ? "ImageOff" : "LoaderCircle"
                        color: Gallery.imageError(thumb.modelData, "thumb") ? Theme.muted : Theme.accentInk
                        width: 24
                        height: 24
                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 900
                            loops: Animation.Infinite
                            running: thumbnailPlaceholder.visible && !Gallery.imageError(thumb.modelData, "thumb") && Preferences.animations
                        }
                    }
                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 10
                            rightMargin: 10
                            bottomMargin: 10
                        }
                        text: thumb.modelData.name
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignHCenter
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                }
                Image {
                    id: thumbnailImage
                    anchors.fill: parent
                    source: Gallery.imageUrl(thumb.modelData, "thumb")
                    sourceSize: Qt.size(480, 300)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: status === Image.Ready
                    opacity: thumb.selected ? 1 : thumb.hovered ? 0.98 : 0.82
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Preferences.motionDuration
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: Theme.thumbnailRadius
                    border.width: thumb.selected ? 3 : 1
                    border.color: thumb.selected ? Theme.accent : Theme.border
                }
                Rectangle {
                    visible: thumb.selected
                    anchors {
                        right: parent.right
                        top: parent.top
                        margins: 12
                    }
                    width: 24
                    height: 24
                    radius: 12
                    color: Theme.accent
                    border.width: 1
                    border.color: Theme.highlight
                    Icon {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        name: "Check"
                        color: Theme.text
                    }
                }
                Text {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        leftMargin: 14
                        rightMargin: 36
                        bottomMargin: 12
                    }
                    visible: thumb.selected || thumb.hovered
                    text: thumb.modelData.name
                    elide: Text.ElideRight
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                    color: "white"
                    style: Text.Outline
                    styleColor: "#a0000000"
                }
                Icon {
                    visible: Gallery.favorite(thumb.modelData)
                    anchors {
                        right: parent.right
                        bottom: parent.bottom
                        rightMargin: 12
                        bottomMargin: 12
                    }
                    width: 14
                    height: 14
                    name: "Heart"
                    color: Theme.rose
                }
            }
            background: Rectangle {
                color: "transparent"
            }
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
        visible: Gallery.empty
        text: Gallery.loading ? "正在读取图片库…" : Gallery.error ? "图片库无法读取，请刷新重试" : !Gallery.images.length ? "壁纸目录为空" : "没有匹配的壁纸"
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 13
    }
}
