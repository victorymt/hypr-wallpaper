import QtQuick
import qs.services
import "../data/Icons.js" as Lucide

Item {
    id: root
    property string name: "Images"
    property color color: Theme.text
    implicitWidth: 18
    implicitHeight: 18
    Image {
        anchors.fill: parent
        sourceSize.width: width * Screen.devicePixelRatio
        sourceSize.height: height * Screen.devicePixelRatio
        source: "data:image/svg+xml;utf8," + encodeURIComponent((Lucide.icons[root.name] || Lucide.icons.Images).replace(/currentColor/g, root.color.toString()))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
}
