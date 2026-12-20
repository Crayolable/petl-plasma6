import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_displayMode: modeCombo.currentIndex

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: modeCombo
            Kirigami.FormData.label: i18n("Taskbar search style:")
            model: [
                i18n("Search icon only (compact)"),
                i18n("Search box")
            ]
        }
    }
}
