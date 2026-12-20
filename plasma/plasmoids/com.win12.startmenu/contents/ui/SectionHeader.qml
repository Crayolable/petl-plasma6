import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3

RowLayout {
    id: headerRoot
    property string title: ""
    property string actionText: ""
    property string chevron: "›"
    property bool chevronLeading: false
    signal actionClicked()

    Layout.fillWidth: true
    Layout.leftMargin: 28
    Layout.rightMargin: 28

    PC3.Label {
        text: headerRoot.title
        font.weight: Font.Bold
        font.pixelSize: 14
    }

    Item { Layout.fillWidth: true }

    MouseArea {
        id: linkArea
        visible: headerRoot.actionText.length > 0
        implicitWidth: linkRow.implicitWidth
        implicitHeight: 24
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: headerRoot.actionClicked()

        RowLayout {
            id: linkRow
            anchors.centerIn: parent
            spacing: 4

            PC3.Label {
                visible: headerRoot.chevronLeading
                text: headerRoot.chevron
                font.pixelSize: 14
                opacity: linkArea.containsMouse ? 0.95 : 0.58
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }
            PC3.Label {
                text: headerRoot.actionText
                font.pixelSize: 12
                opacity: linkArea.containsMouse ? 0.95 : 0.62
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }
            PC3.Label {
                visible: !headerRoot.chevronLeading
                text: headerRoot.chevron
                font.pixelSize: 14
                opacity: linkArea.containsMouse ? 0.95 : 0.58
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }
        }
    }
}
