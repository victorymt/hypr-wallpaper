import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

FocusScope {
    id: root
    property var entries: []
    readonly property bool canRefresh: entries.some(entry => entry.source === "library" || entry.source === "preview")
    readonly property bool canSave: entries.some(entry => entry.source === "settings" && entry.stage === "write")
    readonly property string fullText: entries.map(entry => entry.title + "\n" + entry.message
        + (entry.detail ? "\n" + entry.detail : "")
        + (entry.source === "apply" ? "\n关闭详情后，可用“应用壁纸”重试当前选择。" : "")).join("\n\n");
    property bool copied: false
    readonly property Flickable viewport: scroll.contentItem as Flickable
    signal closeRequested
    implicitWidth: 620
    implicitHeight: 560
    onVisibleChanged: if (visible) {
        copied = false;
        if (viewport) viewport.contentY = 0;
        closeButton.forceActiveFocus();
    }
    onFullTextChanged: copied = false
    function scrollSnapshot() {
        return {contentY: viewport?.contentY ?? 0, contentHeight: viewport?.contentHeight ?? 0,
            height: scroll.availableHeight, cursorPosition: detailText.cursorPosition, length: detailText.length};
    }
    function scrollText(key) {
        if (!viewport) return false;
        const maximum = Math.max(0, viewport.contentHeight - viewport.height);
        let y = viewport.contentY;
        if (key === Qt.Key_Home) y = 0;
        else if (key === Qt.Key_End) y = maximum;
        else if (key === Qt.Key_PageDown) y += viewport.height * 0.9;
        else if (key === Qt.Key_PageUp) y -= viewport.height * 0.9;
        else return false;
        viewport.contentY = Math.max(0, Math.min(maximum, y));
        return true;
    }

    Rectangle {
        x: 0
        y: 6
        width: parent.width
        height: parent.height
        radius: Theme.cardRadius
        color: Theme.shadow
    }
    ClippingRectangle {
        anchors.fill: parent
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.border
        contentUnderBorder: true

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: 1
            color: Theme.highlight
            opacity: 0.65
        }
    }
    MouseArea { anchors.fill: parent; onPressed: root.forceActiveFocus() }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: 10
                color: Theme.errorSoft
                border.width: 1
                border.color: "#45f87171"
                Icon {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    name: "CircleAlert"
                    color: Theme.error
                }
            }
            Text {
                text: "问题详情"
                Layout.fillWidth: true
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Theme.text
            }
            IconButton {
                id: closeButton
                objectName: "closeDetails"
                text: "关闭详情"
                iconName: "X"
                KeyNavigation.tab: detailText
                KeyNavigation.backtab: copyButton
                onClicked: root.closeRequested()
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.borderSubtle
        }
        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                id: detailsScrollBar
                policy: ScrollBar.AsNeeded
                activeFocusOnTab: false
                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: 2
                    color: detailsScrollBar.pressed ? "#75ffffff" : "#38ffffff"
                }
                background: Item {}
            }
            TextArea {
                id: detailText
                objectName: "errorText"
                text: root.fullText
                readOnly: true
                selectByMouse: true
                selectByKeyboard: true
                activeFocusOnTab: true
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                padding: 14
                font.family: Theme.fontFamily
                font.pixelSize: 13
                color: Theme.text
                selectionColor: Theme.accentSoft
                selectedTextColor: Theme.text
                Accessible.name: "完整错误信息"
                KeyNavigation.backtab: closeButton
                KeyNavigation.tab: refreshButton.visible && refreshButton.enabled ? refreshButton : saveButton.visible ? saveButton : copyButton
                Keys.onPressed: event => {
                    if (!(event.modifiers & Qt.ShiftModifier) && root.scrollText(event.key))
                        event.accepted = true;
                }
                background: Rectangle {
                    color: Theme.surfaceInset
                    radius: 12
                    border.width: 1
                    border.color: detailText.activeFocus ? Theme.accentBorder : Theme.borderSubtle
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ActionButton {
                id: refreshButton
                objectName: "retryLibrary"
                visible: root.canRefresh
                enabled: !Gallery.loading
                text: Gallery.loading ? "正在刷新" : "刷新重试"
                KeyNavigation.backtab: detailText
                KeyNavigation.tab: saveButton.visible ? saveButton : copyButton
                onClicked: Gallery.refresh()
            }
            ActionButton {
                id: saveButton
                objectName: "retrySave"
                visible: root.canSave
                enabled: !Preferences.retryingSave
                text: "重试保存"
                KeyNavigation.backtab: refreshButton.visible && refreshButton.enabled ? refreshButton : detailText
                KeyNavigation.tab: copyButton
                onClicked: Preferences.save()
            }
            Item { Layout.fillWidth: true }
            ActionButton {
                id: copyButton
                objectName: "copyDetails"
                text: root.copied ? "已复制" : "复制详情"
                KeyNavigation.backtab: saveButton.visible ? saveButton : refreshButton.visible && refreshButton.enabled ? refreshButton : detailText
                KeyNavigation.tab: closeButton
                onClicked: {
                    Quickshell.clipboardText = root.fullText;
                    root.copied = true;
                }
            }
        }
    }
}
