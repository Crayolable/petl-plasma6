import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation

    ListModel {
        id: stashedFiles
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 220
        Layout.minimumHeight: 140
        Layout.preferredWidth: 260
        Layout.preferredHeight: 200

        Rectangle {
            anchors.fill: parent
            anchors.margins: 8
            radius: 12
            color: dropArea.containsDrag
                   ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16)
                   : Qt.rgba(Kirigami.Theme.backgroundColor.r, Kirigami.Theme.backgroundColor.g, Kirigami.Theme.backgroundColor.b, 0.72)
            border.width: dropArea.containsDrag ? 2 : 1
            border.color: dropArea.containsDrag
                          ? Kirigami.Theme.highlightColor
                          : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)

            DropArea {
                id: dropArea
                anchors.fill: parent
                onDropped: (drop) => {
                    if (drop.hasUrls) {
                        for (let i = 0; i < drop.urls.length; i++) {
                            const urlStr = drop.urls[i].toString();
                            const name = decodeURIComponent(urlStr.split("/").pop() || urlStr);
                            stashedFiles.append({ fileName: name, fileUrl: urlStr });
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    PC3.Label {
                        text: i18n("Dropzone")
                        font.weight: Font.DemiBold
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    PC3.ToolButton {
                        visible: stashedFiles.count > 0
                        icon.name: "edit-clear-all"
                        onClicked: stashedFiles.clear()
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: stashedFiles.count === 0

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignHCenter
                            width: 24
                            height: 24
                            source: "list-add-symbolic"
                            opacity: 0.7
                        }
                        PC3.Label {
                            text: i18n("Drag & Drop temporary\nfiles here")
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: 11
                            opacity: 0.72
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: stashedFiles.count > 0
                    clip: true
                    spacing: 4
                    model: stashedFiles
                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 30
                        radius: 6
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 6
                            Kirigami.Icon {
                                width: 16
                                height: 16
                                source: "document-open"
                            }
                            PC3.Label {
                                Layout.fillWidth: true
                                text: model.fileName
                                elide: Text.ElideRight
                                font.pixelSize: 11
                            }
                            MouseArea {
                                width: 18
                                height: 18
                                onClicked: stashedFiles.remove(index)
                                Kirigami.Icon {
                                    anchors.fill: parent
                                    source: "window-close-symbolic"
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 24
                            onClicked: Qt.openUrlExternally(model.fileUrl)
                        }
                    }
                }
            }
        }
    }
}
