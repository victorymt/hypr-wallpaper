pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root
    readonly property bool busy: operation.running
    property int pendingId: -1
    property int completedId: -1
    signal completed(int imageId)

    function requestApply(imageId) {
        if (busy || !Gallery.images.some(item => item.id === imageId))
            return false;
        pendingId = imageId;
        operation.start();
        return true;
    }

    // The UI phase deliberately has no wallpaper backend or subprocess.
    Timer {
        id: operation
        interval: 850
        onTriggered: {
            root.completedId = root.pendingId;
            root.completed(root.pendingId);
            root.pendingId = -1;
        }
    }
}
