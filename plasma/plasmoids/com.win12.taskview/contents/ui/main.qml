import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20

    compactRepresentation: MouseArea {
        id: btn
        Layout.minimumWidth: 46
        Layout.minimumHeight: 46
        Layout.preferredWidth: 46
        Layout.preferredHeight: 46
        hoverEnabled: true

        onClicked: {
            DBus.SessionBus.asyncCall({
                service: "org.kde.kglobalaccel",
                path: "/component/kwin",
                iface: "org.kde.kglobalaccel.Component",
                member: "invokeShortcut",
                arguments: ["Overview"],
                signature: "(s)"
            });
        }

        Rectangle {
            anchors.centerIn: parent
            width: 44
            height: 44
            radius: 8
            color: btn.containsMouse
                   ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                   : "transparent"

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 38
                height: 38
                roundToIconSize: false
                source: "win12-taskview"
                scale: btn.pressed ? 0.90 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
        }
    }

    fullRepresentation: Item {}
}
