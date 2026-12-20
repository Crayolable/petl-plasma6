import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20

    property string searchQuery: ""

    // The Midnight Glass Start Menu on this widget's panel, if there is one
    function findStartMenu() {
        const panel = Plasmoid.containment;
        if (!panel || !panel.applets) return null;
        for (let i = 0; i < panel.applets.length; ++i) {
            const applet = panel.applets[i];
            if (applet && applet.pluginName === "com.win12.startmenu" && applet.configuration) {
                return applet;
            }
        }
        return null;
    }

    // Open the Start Menu in search mode. Without a Start Menu on this panel,
    // fall back to this widget's own search popup.
    function openSearch() {
        if (root.expanded) {
            root.expanded = false;
            return;
        }
        const startMenu = root.findStartMenu();
        if (startMenu) {
            startMenu.configuration.searchRequest = String(Date.now());
        } else {
            root.expanded = true;
        }
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        query: root.searchQuery
    }

    compactRepresentation: MouseArea {
        id: pillArea
        readonly property bool iconOnly: Plasmoid.configuration.displayMode === 0

        Layout.minimumWidth: iconOnly ? 46 : 250
        Layout.preferredWidth: iconOnly ? 46 : 285
        Layout.maximumWidth: iconOnly ? 46 : 320
        Layout.minimumHeight: iconOnly ? 46 : 36
        Layout.preferredHeight: iconOnly ? 46 : 38
        hoverEnabled: true
        onClicked: root.openSearch()

        // Mode 0 (Default): Search Icon matching Task View dimensions & aesthetic
        Rectangle {
            visible: pillArea.iconOnly
            anchors.centerIn: parent
            width: 44
            height: 44
            radius: 8
            color: pillArea.containsMouse || root.expanded
                   ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                   : "transparent"

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 38
                height: 38
                roundToIconSize: false
                source: "win12-search"
                scale: pillArea.pressed ? 0.90 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
        }

        // Mode 1 (Optional): Search Box
        Rectangle {
            visible: !pillArea.iconOnly
            anchors.centerIn: parent
            width: parent.width - 4
            height: 34
            radius: 8
            color: pillArea.containsMouse || root.expanded
                   ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.13)
                   : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
            border.width: 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 11
                spacing: 8

                Kirigami.Icon {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    Layout.maximumWidth: 14
                    Layout.maximumHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    roundToIconSize: false
                    source: "edit-find-symbolic"
                    opacity: 0.72
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: i18n("Search")
                    font.pixelSize: 12
                    opacity: 0.72
                    elide: Text.ElideRight
                }
            }
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 460
        Layout.minimumHeight: 420
        Layout.preferredWidth: 500
        Layout.preferredHeight: 460

        onVisibleChanged: {
            if (visible) {
                searchInput.forceActiveFocus();
            } else {
                searchInput.text = "";
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            PC3.TextField {
                id: searchInput
                Layout.fillWidth: true
                placeholderText: i18n("Type here to search apps, files, and settings...")
                onTextChanged: root.searchQuery = text
            }

            PC3.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: resultsList
                    clip: true
                    spacing: 4
                    model: runnerModel.count > 0 ? runnerModel.modelForRow(0) : null
                    delegate: MouseArea {
                        width: resultsList.width - 10
                        height: 40
                        hoverEnabled: true
                        onClicked: {
                            resultsList.model.trigger(index, "", null);
                            root.expanded = false;
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: parent.containsMouse
                                   ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                                   : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10
                                Kirigami.Icon {
                                    width: 24
                                    height: 24
                                    source: model.decoration
                                }
                                PC3.Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: model.display
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
