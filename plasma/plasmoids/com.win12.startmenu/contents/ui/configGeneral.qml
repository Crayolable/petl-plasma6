import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.plasma5support as Plasma5Support

KCM.SimpleKCM {
    id: configRoot
    property alias cfg_glassTransparency: glassCheck.checked
    property bool cfg_pinsInitialized: true
    property var cfg_pinnedApps: []
    property string pinFeedbackText: ""
    property string syncFeedbackText: ""

    // Kicker exposes this model as "SimpleFavoritesModel" on Plasma 6.4+ and as
    // "FavoritesModel" on Plasma 6.2/6.3 (same C++ class). Create it at runtime
    // so the widget loads on both.
    function createFavoritesModel(parentObj) {
        const names = ["SimpleFavoritesModel", "FavoritesModel"];
        for (let i = 0; i < names.length; ++i) {
            try {
                return Qt.createQmlObject(
                    "import org.kde.plasma.private.kicker as Kicker\nKicker." + names[i] + " { enabled: true }",
                    parentObj, "win12FavoritesModel");
            } catch (e) {
            }
        }
        console.warn("win12 startmenu: no Kicker favorites model available");
        return null;
    }

    readonly property QtObject configPinProbe: createFavoritesModel(configRoot)

    function pinExists(pinId) {
        if (!pinId) return false;
        const clean = String(pinId).trim();
        if (clean.length === 0) return false;
        if (!configPinProbe) return true;
        configPinProbe.favorites = [clean];
        return configPinProbe.count > 0;
    }

    Plasma5Support.DataSource {
        id: accentSyncRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const code = (data && data["exit code"] !== undefined) ? Number(data["exit code"]) : 0;
            disconnectSource(sourceName);
            configRoot.syncFeedbackText = (code === 0)
                ? i18n("Synced theme, Kvantum, GTK, and Start icon to your current KDE accent color.")
                : i18nc("%1 is a file path", "Could not find %1. Re-run ./scripts/install.sh first.", "~/.local/share/win12-theme/sync-colors.py");
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        QQC2.CheckBox {
            id: glassCheck
            text: i18n("Enable clear glass transparency for taskbar & Start Menu")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: i18n("When unchecked (default), uses the standard frosted dark blur. When checked, switches the taskbar and Start Menu to clear, high-transparency frosted glass.")
            font.pixelSize: 11
            opacity: 0.7
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            QQC2.Button {
                text: i18n("Sync Accent Color Now")
                icon.name: "preferences-desktop-color"
                onClicked: {
                    configRoot.syncFeedbackText = i18n("Syncing accent palette…");
                    accentSyncRunner.connectSource("python3 \"${XDG_DATA_HOME:-$HOME/.local/share}/win12-theme/sync-colors.py\" --apply");
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                visible: configRoot.syncFeedbackText.length > 0
                text: configRoot.syncFeedbackText
                font.pixelSize: 11
                opacity: 0.8
            }
        }

        Kirigami.Separator {
            Layout.fillWidth: true
        }

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: i18n("Manage apps pinned to the Start Menu. You can also drag pins to reorder them, right-click any app in Start, or drag .desktop files onto the Pinned grid.")
                opacity: 0.8
            }
            QQC2.Button {
                text: i18n("Reset Defaults")
                icon.name: "edit-reset"
                onClicked: {
                    configRoot.cfg_pinnedApps = [];
                    configRoot.cfg_pinsInitialized = false;
                    configRoot.pinFeedbackText = i18n("Click Apply to re-detect your default browser & default pins.");
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            QQC2.TextField {
                id: addField
                Layout.fillWidth: true
                placeholderText: i18n("Add desktop ID (e.g. org.kde.dolphin.desktop)")
                onTextChanged: {
                    if (configRoot.pinFeedbackText.length > 0) configRoot.pinFeedbackText = "";
                }
                onAccepted: addBtn.clicked()
            }

            QQC2.Button {
                id: addBtn
                text: i18n("Add")
                icon.name: "list-add"
                enabled: addField.text.trim().length > 0
                onClicked: {
                    let id = addField.text.trim();
                    if (!configRoot.pinExists(id) && id.indexOf(".desktop") === -1 && configRoot.pinExists(id + ".desktop")) {
                        id = id + ".desktop";
                    }
                    if (!configRoot.pinExists(id)) {
                        configRoot.pinFeedbackText = i18nc("%1 is an application desktop file ID", "\"%1\" was not found in installed applications.", addField.text.trim());
                        return;
                    }
                    const list = Array.from(configRoot.cfg_pinnedApps);
                    if (list.indexOf(id) === -1) {
                        list.push(id);
                        configRoot.cfg_pinnedApps = list;
                        configRoot.cfg_pinsInitialized = true;
                    }
                    addField.text = "";
                    configRoot.pinFeedbackText = "";
                }
            }
        }

        QQC2.Label {
            Layout.fillWidth: true
            visible: configRoot.pinFeedbackText.length > 0
            text: configRoot.pinFeedbackText
            color: Kirigami.Theme.neutralTextColor
            font.pixelSize: 11
        }

        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 220

            ListView {
                id: pinsList
                clip: true
                spacing: 4
                model: configRoot.cfg_pinnedApps

                delegate: QQC2.ItemDelegate {
                    width: pinsList.width - 12
                    contentItem: RowLayout {
                        spacing: 8
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: modelData
                            elide: Text.ElideRight
                        }
                        QQC2.ToolButton {
                            icon.name: "go-up"
                            enabled: index > 0
                            onClicked: {
                                const list = Array.from(configRoot.cfg_pinnedApps);
                                const tmp = list[index - 1];
                                list[index - 1] = list[index];
                                list[index] = tmp;
                                configRoot.cfg_pinnedApps = list;
                            }
                        }
                        QQC2.ToolButton {
                            icon.name: "go-down"
                            enabled: index < configRoot.cfg_pinnedApps.length - 1
                            onClicked: {
                                const list = Array.from(configRoot.cfg_pinnedApps);
                                const tmp = list[index + 1];
                                list[index + 1] = list[index];
                                list[index] = tmp;
                                configRoot.cfg_pinnedApps = list;
                            }
                        }
                        QQC2.ToolButton {
                            icon.name: "list-remove"
                            onClicked: {
                                const list = Array.from(configRoot.cfg_pinnedApps);
                                list.splice(index, 1);
                                configRoot.cfg_pinnedApps = list;
                            }
                        }
                    }
                }
            }
        }
    }
}
