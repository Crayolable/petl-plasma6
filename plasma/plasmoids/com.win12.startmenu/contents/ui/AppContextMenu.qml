import QtQuick
import org.kde.plasma.components as PC3

PC3.Menu {
    id: menuRoot

    property var startRoot
    property int pinnedCount: 0

    property string targetPinId: ""
    property var targetModel: null
    property int targetRow: -1
    property var targetTaskbarAction: null
    property bool fromPinnedGrid: false

    function openFor(anchorItem, pinId, srcModel, rowIdx, actionList, isFromPinned) {
        targetPinId = pinId;
        targetModel = srcModel;
        targetRow = rowIdx;
        targetTaskbarAction = startRoot.findTaskbarAction(actionList);
        fromPinnedGrid = isFromPinned;
        popup(anchorItem);
    }

    PC3.MenuItem {
        visible: !menuRoot.fromPinnedGrid && menuRoot.targetPinId.length > 0 && !menuRoot.startRoot.isPinned(menuRoot.targetPinId)
        height: visible ? implicitHeight : 0
        text: i18n("Pin to Start")
        icon.name: "pin"
        onTriggered: menuRoot.startRoot.pinApp(menuRoot.targetPinId)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid || (menuRoot.targetPinId.length > 0 && menuRoot.startRoot.isPinned(menuRoot.targetPinId))
        height: visible ? implicitHeight : 0
        text: i18n("Unpin from Start")
        icon.name: "window-unpin"
        onTriggered: menuRoot.startRoot.unpinApp(menuRoot.targetPinId, menuRoot.fromPinnedGrid ? menuRoot.targetRow : -1)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid && menuRoot.targetRow > 0
        height: visible ? implicitHeight : 0
        text: i18n("Move Left")
        icon.name: "go-previous"
        onTriggered: menuRoot.startRoot.movePin(menuRoot.targetPinId, -1, menuRoot.targetRow)
    }

    PC3.MenuItem {
        visible: menuRoot.fromPinnedGrid && menuRoot.targetRow >= 0 && menuRoot.targetRow < menuRoot.pinnedCount - 1
        height: visible ? implicitHeight : 0
        text: i18n("Move Right")
        icon.name: "go-next"
        onTriggered: menuRoot.startRoot.movePin(menuRoot.targetPinId, 1, menuRoot.targetRow)
    }

    PC3.MenuItem {
        visible: menuRoot.targetTaskbarAction !== null && menuRoot.targetModel !== null
        height: visible ? implicitHeight : 0
        text: i18n("Pin to Taskbar")
        icon.name: "window-pin"
        onTriggered: {
            if (menuRoot.targetModel && menuRoot.targetTaskbarAction) {
                menuRoot.targetModel.trigger(
                    menuRoot.targetRow,
                    menuRoot.targetTaskbarAction.actionId,
                    menuRoot.targetTaskbarAction.actionArgument
                );
            }
        }
    }
}
