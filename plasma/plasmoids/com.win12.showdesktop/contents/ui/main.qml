import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20
    toolTipMainText: i18n("Show Desktop")
    toolTipSubText: i18n("Toggle showing the desktop")

    compactRepresentation: PlasmaCore.ToolTipArea {
        id: tooltipArea
        Layout.minimumWidth: 26
        Layout.preferredWidth: 26
        Layout.maximumWidth: 26
        Layout.fillHeight: true
        mainText: root.toolTipMainText
        subText: root.toolTipSubText
        active: true

        MouseArea {
            id: btn
            anchors.fill: parent
            hoverEnabled: true

            onClicked: {
                DBus.SessionBus.asyncCall({
                    service: "org.kde.kglobalaccel",
                    path: "/component/kwin",
                    iface: "org.kde.kglobalaccel.Component",
                    member: "invokeShortcut",
                    arguments: ["Show Desktop"],
                    signature: "(s)"
                });
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 20
                height: 20
                roundToIconSize: false
                source: "win12-showdesktop"
                active: btn.containsMouse
                scale: btn.pressed ? 0.90 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
        }
    }

    fullRepresentation: Item {}
}
