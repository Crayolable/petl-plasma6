import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

Item {
    id: footerRoot

    property var kuser
    property var sessionManagement
    property real bleedLeft: 9
    property real bleedRight: 9
    property real bleedBottom: 9
    signal closeRequested()

    // There is no "systemsettings://" URL handler, so launch the app directly.
    Plasma5Support.DataSource {
        id: settingsLauncher
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) { disconnectSource(sourceName); }
    }

    function closeMenus() {
        if (powerMenu.visible) powerMenu.close();
    }

    Layout.fillWidth: true
    Layout.preferredHeight: 54

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -footerRoot.bleedLeft
        anchors.rightMargin: -footerRoot.bleedRight
        anchors.bottomMargin: -footerRoot.bleedBottom
        topLeftRadius: 0
        topRightRadius: 0
        bottomLeftRadius: 11
        bottomRightRadius: 11
        color: Qt.rgba(0, 0, 0, 0.22)

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: footerRoot.bleedLeft + 28
            anchors.rightMargin: footerRoot.bleedRight + 22
            spacing: 12

            RowLayout {
                spacing: 10

                Rectangle {
                    width: 32
                    height: 32
                    radius: 16
                    color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25)
                    clip: true

                    Image {
                        id: avatarImage
                        anchors.fill: parent
                        source: footerRoot.kuser ? footerRoot.kuser.faceIconUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready
                    }
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: "user-identity"
                        visible: avatarImage.status !== Image.Ready
                    }
                }

                PC3.Label {
                    text: footerRoot.kuser ? (footerRoot.kuser.fullName || footerRoot.kuser.loginName) : ""
                    font.weight: Font.Medium
                    font.pixelSize: 13
                }
            }

            Item { Layout.fillWidth: true }

            PC3.ToolButton {
                icon.name: "configure-symbolic"
                PC3.ToolTip.visible: hovered
                PC3.ToolTip.text: i18n("Settings")
                onClicked: {
                    footerRoot.closeRequested();
                    settingsLauncher.connectSource("systemsettings >/dev/null 2>&1 &");
                }
            }

            PC3.ToolButton {
                icon.name: "system-shutdown-symbolic"
                PC3.ToolTip.visible: hovered
                PC3.ToolTip.text: i18n("Power")
                onClicked: powerMenu.open()

                PC3.Menu {
                    id: powerMenu
                    y: -powerMenu.height

                    PC3.MenuItem {
                        text: i18n("Lock")
                        icon.name: "system-lock-screen"
                        onTriggered: { footerRoot.closeRequested(); footerRoot.sessionManagement.lock(); }
                    }
                    PC3.MenuItem {
                        text: i18n("Sleep")
                        icon.name: "system-suspend"
                        onTriggered: { footerRoot.closeRequested(); footerRoot.sessionManagement.suspend(); }
                    }
                    PC3.MenuItem {
                        text: i18n("Sign Out")
                        icon.name: "system-log-out"
                        onTriggered: { footerRoot.closeRequested(); footerRoot.sessionManagement.requestLogout(); }
                    }
                    PC3.MenuSeparator {}
                    PC3.MenuItem {
                        text: i18n("Restart")
                        icon.name: "system-reboot"
                        onTriggered: { footerRoot.closeRequested(); footerRoot.sessionManagement.requestReboot(); }
                    }
                    PC3.MenuItem {
                        text: i18n("Shut Down")
                        icon.name: "system-shutdown"
                        onTriggered: { footerRoot.closeRequested(); footerRoot.sessionManagement.requestShutdown(); }
                    }
                }
            }
        }
    }
}
