import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 20

    // Active view: 0 = Home, 1 = All apps, 2 = More Recommended, 3 = Search results
    property int activeView: 0
    property string searchQuery: ""
    property Item panelRootItem: null

    // Search-only mode: opened from the taskbar search button. The menu starts
    // as just the search box and grows to the full results view once the user types.
    property bool searchOnly: false
    property double lastHiddenAt: 0
    property bool lastHiddenWasSearch: false

    // The taskbar search button asks for search mode by writing a new value to
    // this key through the Plasma scripting interface.
    readonly property string searchRequest: Plasmoid.configuration.searchRequest || ""
    onSearchRequestChanged: {
        if (searchRequest.length === 0) return;
        if (root.expanded) {
            if (root.searchOnly) {
                root.expanded = false;
            } else {
                root.activeView = 0;
            }
            return;
        }
        // The click on the search button already closed our search popup;
        // treat it as a toggle instead of reopening.
        if (root.lastHiddenWasSearch && Date.now() - root.lastHiddenAt < 400) return;
        root.activeView = 0;
        root.searchOnly = true;
        root.expanded = true;
    }

    KCoreAddons.KUser { id: currentUser }
    Sessions.SessionManagement { id: sessionManager }

    Kicker.RootModel {
        id: rootModel
        autoPopulate: true
        appNameFormat: 0
        flat: true
        sorted: true
        showSeparators: false
        appletInterface: root
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
    }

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

    readonly property QtObject favoritesModel: {
        const m = createFavoritesModel(root);
        if (m) m.favorites = Qt.binding(() => Plasmoid.configuration.pinnedApps);
        return m;
    }
    readonly property QtObject pinProbeModel: createFavoritesModel(root)

    Kicker.RecentUsageModel {
        id: recommendedModel
        ordering: Kicker.RecentUsageModel.Recent
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        query: root.searchQuery
    }

    Plasma5Support.DataSource {
        id: themeRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName) { disconnectSource(sourceName); }
    }

    Plasma5Support.DataSource {
        id: browserQueryRunner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            const out = (data && data["stdout"]) ? String(data["stdout"]) : "";
            disconnectSource(sourceName);
            root.seedVerifiedDefaultPins(out);
        }
    }

    readonly property var browserFallbackCandidates: [
        "org.mozilla.firefox.desktop",
        "firefox.desktop",
        "com.brave.Browser.desktop",
        "brave-browser.desktop",
        "com.google.Chrome.desktop",
        "google-chrome.desktop",
        "org.chromium.Chromium.desktop",
        "chromium.desktop",
        "app.zen_browser.zen.desktop",
        "io.gitlab.librewolf-community.desktop",
        "com.microsoft.Edge.desktop",
        "microsoft-edge.desktop",
        "com.vivaldi.Vivaldi.desktop",
        "vivaldi-stable.desktop",
        "com.opera.Opera.desktop",
        "org.kde.falkon.desktop",
        "org.gnome.Epiphany.desktop"
    ]

    function applyTransparencyMode(enabled) {
        const theme = enabled ? "Win12-Adaptive-Glass" : "Win12-Adaptive";
        const blur = enabled ? "6" : "15";
        const noise = enabled ? "1" : "6";
        const cmd = "kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength " + blur
                  + " && kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength " + noise
                  + " && plasma-apply-desktoptheme " + theme
                  + " && (dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect string:blur 2>/dev/null"
                  + " || qdbus-qt6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect blur 2>/dev/null"
                  + " || qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect blur 2>/dev/null || true)"
                  + " && (dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect string:contrast 2>/dev/null"
                  + " || qdbus-qt6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect contrast 2>/dev/null"
                  + " || qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect contrast 2>/dev/null || true)";
        themeRunner.connectSource(cmd);
    }

    function pinExists(pinId) {
        if (!pinId) return false;
        const clean = String(pinId).trim();
        if (clean.length === 0) return false;
        if (!pinProbeModel) return true;
        pinProbeModel.favorites = [clean];
        return pinProbeModel.count > 0;
    }

    function seedVerifiedDefaultPins(detectedBrowserRaw) {
        const verified = [];
        function addVerified(id) {
            if (id && verified.indexOf(id) === -1 && root.pinExists(id)) {
                verified.push(id);
            }
        }

        let browserId = detectedBrowserRaw ? String(detectedBrowserRaw).trim().split("\n")[0].trim() : "";
        if (browserId.startsWith("!")) browserId = browserId.slice(1);
        const slashIdx = browserId.lastIndexOf("/");
        if (slashIdx >= 0) browserId = browserId.slice(slashIdx + 1);
        if (browserId.length > 0 && !root.pinExists(browserId) && browserId.indexOf(".desktop") === -1 && root.pinExists(browserId + ".desktop")) {
            browserId = browserId + ".desktop";
        }

        if (browserId.length > 0 && root.pinExists(browserId)) {
            addVerified(browserId);
        } else {
            for (let i = 0; i < root.browserFallbackCandidates.length; i++) {
                const cand = root.browserFallbackCandidates[i];
                if (root.pinExists(cand)) {
                    addVerified(cand);
                    break;
                }
            }
        }

        addVerified("org.kde.dolphin.desktop");
        addVerified("org.kde.konsole.desktop");
        addVerified("io.github.kolunmi.Bazaar.desktop");

        Plasmoid.configuration.pinnedApps = verified;
        Plasmoid.configuration.pinsInitialized = true;
    }

    function sanitizePinnedApps() {
        const current = Array.from(Plasmoid.configuration.pinnedApps);
        const cleaned = [];
        let changed = false;
        for (let i = 0; i < current.length; i++) {
            const item = String(current[i]).trim();
            if (item.length > 0 && cleaned.indexOf(item) === -1 && root.pinExists(item)) {
                cleaned.push(item);
            } else {
                changed = true;
            }
        }
        if (changed) {
            Plasmoid.configuration.pinnedApps = cleaned;
        }
    }

    function ensurePinsInitialized() {
        if (!Plasmoid.configuration.pinsInitialized) {
            if (Array.from(Plasmoid.configuration.pinnedApps).length > 0) {
                root.sanitizePinnedApps();
                Plasmoid.configuration.pinsInitialized = true;
            } else {
                browserQueryRunner.connectSource(
                    "xdg-settings get default-web-browser 2>/dev/null "
                    + "|| xdg-mime query default x-scheme-handler/https 2>/dev/null "
                    + "|| xdg-mime query default text/html 2>/dev/null || true"
                );
            }
        } else {
            root.sanitizePinnedApps();
        }
    }

    function resolvePinId(favId, itemUrl) {
        if (favId && String(favId).length > 0) return String(favId);
        if (itemUrl) {
            const s = String(itemUrl);
            if (s.startsWith("applications:")) return s.slice("applications:".length);
            const slash = s.lastIndexOf("/");
            const base = slash >= 0 ? s.slice(slash + 1) : s;
            if (base.endsWith(".desktop")) return base;
        }
        return "";
    }

    function isPinned(pinId) {
        return !!pinId && Array.from(Plasmoid.configuration.pinnedApps).indexOf(pinId) !== -1;
    }

    function pinApp(pinId) {
        if (!pinId || !root.pinExists(pinId)) return;
        const clean = String(pinId).trim();
        const list = Array.from(Plasmoid.configuration.pinnedApps);
        if (list.indexOf(clean) === -1) {
            list.push(clean);
            Plasmoid.configuration.pinnedApps = list;
        }
    }

    function unpinApp(pinId, fallbackRow) {
        const list = Array.from(Plasmoid.configuration.pinnedApps);
        let idx = pinId ? list.indexOf(pinId) : -1;
        if (idx === -1 && fallbackRow !== undefined && fallbackRow >= 0 && fallbackRow < list.length) {
            idx = fallbackRow;
        }
        if (idx !== -1) {
            list.splice(idx, 1);
            Plasmoid.configuration.pinnedApps = list;
        }
    }

    function reorderPin(fromIdx, toIdx) {
        const list = Array.from(Plasmoid.configuration.pinnedApps);
        if (fromIdx < 0 || fromIdx >= list.length || toIdx < 0 || toIdx >= list.length || fromIdx === toIdx) {
            return;
        }
        const item = list.splice(fromIdx, 1)[0];
        list.splice(toIdx, 0, item);
        Plasmoid.configuration.pinnedApps = list;
    }

    function movePin(pinId, delta, fallbackRow) {
        const list = Array.from(Plasmoid.configuration.pinnedApps);
        let idx = pinId ? list.indexOf(pinId) : -1;
        if (idx === -1 && fallbackRow !== undefined && fallbackRow >= 0 && fallbackRow < list.length) {
            idx = fallbackRow;
        }
        const target = idx + delta;
        if (idx !== -1 && target >= 0 && target < list.length) {
            const tmp = list[target];
            list[target] = list[idx];
            list[idx] = tmp;
            Plasmoid.configuration.pinnedApps = list;
        }
    }

    function findTaskbarAction(actionList) {
        if (!actionList) return null;
        for (let i = 0; i < actionList.length; i++) {
            const act = actionList[i];
            if (act && (act.actionId === "addToTaskManager" || act.actionId === "addToPanel")) {
                return act;
            }
        }
        return null;
    }

    Component.onCompleted: Qt.callLater(root.ensurePinsInitialized)

    Connections {
        target: Plasmoid.configuration
        function onGlassTransparencyChanged() {
            root.applyTransparencyMode(Plasmoid.configuration.glassTransparency);
        }
        function onPinsInitializedChanged() {
            if (!Plasmoid.configuration.pinsInitialized) {
                root.ensurePinsInitialized();
            }
        }
    }

    compactRepresentation: MouseArea {
        id: compactRoot
        Layout.minimumWidth: 46
        Layout.minimumHeight: 46
        Layout.preferredWidth: 46
        Layout.preferredHeight: 46
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        function syncCompactHost() {
            let p = compactRoot.parent;
            let topItem = compactRoot;
            while (p) {
                if (p.expandedFeedback !== undefined && p.expandedFeedback !== null) {
                    p.expandedFeedback.visible = false;
                    p.expandedFeedback.opacity = 0;
                }
                topItem = p;
                p = p.parent;
            }
            if (topItem && topItem !== compactRoot) {
                root.panelRootItem = topItem;
            }
        }

        Component.onCompleted: syncCompactHost()
        onParentChanged: syncCompactHost()

        Connections {
            target: root
            function onExpandedChanged() { compactRoot.syncCompactHost(); }
        }

        Item {
            anchors.centerIn: parent
            width: 38
            height: 38
            scale: compactRoot.pressed ? 0.90 : 1.0
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            readonly property bool isActive: root.expanded || compactRoot.pressed
            readonly property bool isHover: !isActive && compactRoot.containsMouse

            Kirigami.Icon {
                anchors.fill: parent
                roundToIconSize: false
                source: "start-here-win12"
                opacity: (!parent.isActive && !parent.isHover) ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
            Kirigami.Icon {
                anchors.fill: parent
                roundToIconSize: false
                source: "start-here-win12-hover"
                opacity: parent.isHover ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
            Kirigami.Icon {
                anchors.fill: parent
                roundToIconSize: false
                source: "start-here-win12-active"
                opacity: parent.isActive ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
        }
    }

    fullRepresentation: FocusScope {
        id: fullRoot
        focus: true

        readonly property int pinnedRows: Math.max(1, Math.min(3, Math.ceil(Math.max(1, favoritesModel.count) / 6)))
        readonly property int recRows: Math.max(1, Math.min(3, Math.ceil(Math.min(6, Math.max(1, recommendedModel.count)) / 2)))
        readonly property int homeHeight: 20 + 36 + 18 + 24 + 14 + (pinnedRows * 84) + 42 + 14 + (recRows * 54) + 16 + 54
        readonly property int popupGap: 18
        readonly property bool compactSearch: root.searchOnly && root.activeView !== 3
        readonly property int compactSearchHeight: 20 + 36 + 16

        readonly property var popupWin: fullRoot.Window.window
        readonly property real bleedLeft: popupWin && popupWin.leftPadding !== undefined ? Math.max(0, popupWin.leftPadding - 1) : 9
        readonly property real bleedRight: popupWin && popupWin.rightPadding !== undefined ? Math.max(0, popupWin.rightPadding - 1) : 9
        readonly property real bleedBottom: popupWin && popupWin.bottomPadding !== undefined ? Math.max(0, popupWin.bottomPadding - 1) : 9

        Layout.minimumWidth: 620
        Layout.preferredWidth: 640
        Layout.minimumHeight: compactSearch ? compactSearchHeight : (root.activeView === 0 ? homeHeight : 572)
        Layout.preferredHeight: compactSearch ? compactSearchHeight : (root.activeView === 0 ? homeHeight : 572)
        Layout.maximumHeight: compactSearch ? compactSearchHeight : Number.POSITIVE_INFINITY

        onCompactSearchChanged: {
            const win = fullRoot.popupWin;
            if (win && win.queuePositionUpdate) Qt.callLater(function() {
                if (win && win.queuePositionUpdate) win.queuePositionUpdate();
            });
        }

        function focusSearchNow() {
            searchField.forceActiveFocus();
            Qt.callLater(function() {
                if (fullRoot.visible) searchField.forceActiveFocus();
            });
        }

        function applyFloatingDialog() {
            const win = fullRoot.Window.window;
            if (!win) return;
            const panelRoot = root.panelRootItem;
            if (panelRoot && win.visualParent !== panelRoot) {
                win.visualParent = panelRoot;
            }
            if (win.floating !== undefined && !win.floating) {
                win.floating = true;
            }
            if (win.removeBorderStrategy !== undefined && win.removeBorderStrategy !== PlasmaCore.AppletPopup.AtScreenEdges) {
                win.removeBorderStrategy = PlasmaCore.AppletPopup.AtScreenEdges;
            }
            if (win.margin !== undefined && win.margin !== fullRoot.popupGap) {
                win.margin = fullRoot.popupGap;
            }
            fullRoot.anchors.bottomMargin = 0;
            if (win.queuePositionUpdate) {
                win.queuePositionUpdate();
                Qt.callLater(function() {
                    if (win && win.queuePositionUpdate) win.queuePositionUpdate();
                });
            }
        }

        function resetMenuState() {
            if (root.searchOnly || !root.lastHiddenWasSearch) {
                root.lastHiddenAt = Date.now();
                root.lastHiddenWasSearch = root.searchOnly;
            }
            root.searchOnly = false;
            if (appContextMenu.visible) appContextMenu.close();
            footerBar.closeMenus();
            searchField.text = "";
            root.searchQuery = "";
            root.activeView = 0;
        }

        // Type anywhere in the Start Menu to begin searching immediately
        Keys.onPressed: function(event) {
            if (!searchField.activeFocus
                    && event.text && event.text.length > 0
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    && event.key !== Qt.Key_Escape && event.key !== Qt.Key_Tab
                    && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) {
                searchField.forceActiveFocus();
                searchField.text += event.text;
                event.accepted = true;
            }
        }

        AppContextMenu {
            id: appContextMenu
            startRoot: root
            pinnedCount: favoritesModel.count
        }

        Connections {
            target: root
            function onExpandedChanged() {
                if (root.expanded) {
                    fullRoot.applyFloatingDialog();
                    fullRoot.focusSearchNow();
                } else {
                    fullRoot.resetMenuState();
                }
            }
        }

        Connections {
            target: fullRoot.popupWin
            ignoreUnknownSignals: true
            function onActiveChanged() {
                if (fullRoot.popupWin && fullRoot.popupWin.active && root.expanded) {
                    fullRoot.focusSearchNow();
                }
            }
            function onVisibleChanged() {
                if (fullRoot.popupWin && fullRoot.popupWin.visible) {
                    fullRoot.applyFloatingDialog();
                    fullRoot.focusSearchNow();
                } else {
                    fullRoot.resetMenuState();
                }
            }
            function onVisualParentChanged() {
                const panelRoot = root.panelRootItem;
                if (fullRoot.popupWin && panelRoot && fullRoot.popupWin.visualParent !== panelRoot) {
                    fullRoot.popupWin.visualParent = panelRoot;
                    if (fullRoot.popupWin.queuePositionUpdate) fullRoot.popupWin.queuePositionUpdate();
                }
            }
            function onMarginChanged() {
                if (fullRoot.popupWin && fullRoot.popupWin.margin !== fullRoot.popupGap) {
                    fullRoot.popupWin.margin = fullRoot.popupGap;
                    if (fullRoot.popupWin.queuePositionUpdate) fullRoot.popupWin.queuePositionUpdate();
                }
            }
            function onFloatingChanged() {
                if (fullRoot.popupWin && !fullRoot.popupWin.floating) {
                    fullRoot.popupWin.floating = true;
                }
            }
        }

        Component.onCompleted: {
            applyFloatingDialog();
            if (visible) focusSearchNow();
        }
        Window.onWindowChanged: applyFloatingDialog()
        onActiveFocusChanged: { if (activeFocus && visible) focusSearchNow(); }
        onVisibleChanged: {
            if (visible && root.expanded) {
                applyFloatingDialog();
                focusSearchNow();
            } else if (!visible) {
                resetMenuState();
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 20
                Layout.bottomMargin: 16
                Layout.leftMargin: 0
                Layout.rightMargin: 0
                spacing: 18

                // Top search input
                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 28
                    Layout.rightMargin: 28
                    Layout.preferredHeight: 36
                    radius: 8
                    color: Plasmoid.configuration.glassTransparency
                           ? Qt.rgba(0, 0, 0, searchField.activeFocus ? 0.34 : 0.26)
                           : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, searchField.activeFocus ? 0.11 : 0.07)
                    border.width: Plasmoid.configuration.glassTransparency ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.12)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 9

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

                        TextInput {
                            id: searchField
                            focus: true
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            color: Kirigami.Theme.textColor
                            selectionColor: Kirigami.Theme.highlightColor
                            font.pixelSize: 12
                            clip: true
                            text: root.searchQuery

                            onTextChanged: {
                                root.searchQuery = text;
                                root.activeView = text.length > 0 ? 3 : 0;
                            }
                            Keys.onReturnPressed: {
                                if (searchList.model && searchList.count > 0) {
                                    searchList.model.trigger(0, "", null);
                                    root.expanded = false;
                                }
                            }
                            Keys.onEscapePressed: {
                                if (text.length > 0) {
                                    text = "";
                                } else if (root.activeView !== 0) {
                                    root.activeView = 0;
                                } else {
                                    root.expanded = false;
                                }
                            }

                            PC3.Label {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: i18n("Type here to search")
                                color: Kirigami.Theme.textColor
                                opacity: 0.65
                                font.pixelSize: 12
                                visible: searchField.text.length === 0
                            }
                        }

                        MouseArea {
                            width: 22
                            height: 22
                            visible: searchField.text.length > 0
                            hoverEnabled: true
                            onClicked: {
                                searchField.text = "";
                                searchField.forceActiveFocus();
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 13
                                height: 13
                                source: "edit-clear-symbolic"
                                opacity: parent.containsMouse ? 1.0 : 0.68
                            }
                        }
                    }
                }

                StackLayout {
                    visible: !fullRoot.compactSearch
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: root.activeView

                    // View 0: Home (Pinned + Recommended)
                    ColumnLayout {
                        spacing: 14

                        SectionHeader {
                            title: i18n("Pinned")
                            actionText: i18n("All apps")
                            onActionClicked: root.activeView = 1
                        }

                        GridView {
                            id: pinnedGrid
                            property int draggedIndex: -1
                            property int dropTargetIndex: -1

                            Layout.fillWidth: true
                            Layout.leftMargin: -8
                            Layout.rightMargin: -8
                            Layout.preferredHeight: fullRoot.pinnedRows * 84
                            cellWidth: Math.floor(width / 6)
                            cellHeight: 84
                            interactive: count > 18
                            clip: true
                            model: favoritesModel

                            DropArea {
                                anchors.fill: parent
                                onDropped: function(drop) {
                                    if (!drop.hasUrls) return;
                                    for (let i = 0; i < drop.urls.length; i++) {
                                        const pinId = root.resolvePinId("", drop.urls[i]);
                                        if (pinId.length > 0) root.pinApp(pinId);
                                    }
                                }
                            }

                            delegate: MouseArea {
                                id: pinTile
                                width: pinnedGrid.cellWidth
                                height: pinnedGrid.cellHeight
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton

                                property real pressX: 0
                                property real pressY: 0
                                property bool isDragging: false

                                cursorShape: isDragging ? Qt.ClosedHandCursor : Qt.ArrowCursor

                                onPressed: function(mouse) {
                                    if (mouse.button === Qt.LeftButton) {
                                        pressX = mouse.x;
                                        pressY = mouse.y;
                                        isDragging = false;
                                    }
                                }

                                onPositionChanged: function(mouse) {
                                    if (!(mouse.buttons & Qt.LeftButton)) return;
                                    if (!isDragging && (Math.abs(mouse.x - pressX) > 8 || Math.abs(mouse.y - pressY) > 8)) {
                                        isDragging = true;
                                        pinnedGrid.draggedIndex = index;
                                        pinnedGrid.dropTargetIndex = index;
                                    }
                                    if (isDragging) {
                                        const pt = pinTile.mapToItem(pinnedGrid, mouse.x, mouse.y);
                                        const col = Math.max(0, Math.min(5, Math.floor(pt.x / pinnedGrid.cellWidth)));
                                        const row = Math.max(0, Math.floor((pt.y + pinnedGrid.contentY) / pinnedGrid.cellHeight));
                                        pinnedGrid.dropTargetIndex = Math.max(0, Math.min(favoritesModel.count - 1, row * 6 + col));
                                    }
                                }

                                onReleased: {
                                    if (!isDragging) return;
                                    const fromIdx = pinnedGrid.draggedIndex;
                                    const toIdx = pinnedGrid.dropTargetIndex;
                                    pinnedGrid.draggedIndex = -1;
                                    pinnedGrid.dropTargetIndex = -1;
                                    isDragging = false;
                                    if (fromIdx !== -1 && toIdx !== -1 && fromIdx !== toIdx) {
                                        root.reorderPin(fromIdx, toIdx);
                                    }
                                }

                                onCanceled: {
                                    if (!isDragging) return;
                                    pinnedGrid.draggedIndex = -1;
                                    pinnedGrid.dropTargetIndex = -1;
                                    isDragging = false;
                                }

                                onClicked: function(mouse) {
                                    if (isDragging) return;
                                    if (mouse.button === Qt.RightButton) {
                                        appContextMenu.openFor(this, root.resolvePinId(model.favoriteId, model.url), favoritesModel, index, model.actionList, true);
                                    } else {
                                        favoritesModel.trigger(index, "", null);
                                        root.expanded = false;
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 8
                                    readonly property bool isBeingDragged: pinnedGrid.draggedIndex === index
                                    readonly property bool isDropTarget: pinnedGrid.draggedIndex !== -1 && pinnedGrid.dropTargetIndex === index && pinnedGrid.draggedIndex !== index
                                    opacity: isBeingDragged ? 0.45 : 1.0
                                    scale: isBeingDragged ? 0.94 : 1.0
                                    Behavior on opacity { NumberAnimation { duration: 100 } }
                                    Behavior on scale { NumberAnimation { duration: 100 } }
                                    color: isDropTarget
                                           ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22)
                                           : "transparent"
                                    border.width: isDropTarget ? 1 : 0
                                    border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.70)

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 5
                                        Kirigami.Icon {
                                            Layout.alignment: Qt.AlignHCenter
                                            width: 36
                                            height: 36
                                            source: model.decoration
                                            active: pinTile.containsMouse
                                        }
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            font.pixelSize: 11
                                            text: model.display
                                            opacity: pinTile.containsMouse ? 1.0 : 0.86
                                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }
                        }

                        SectionHeader {
                            Layout.topMargin: 4
                            title: i18n("Recommended")
                            actionText: i18n("More")
                            onActionClicked: root.activeView = 2
                        }

                        GridView {
                            id: recGrid
                            Layout.fillWidth: true
                            Layout.preferredHeight: fullRoot.recRows * 54
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            cellWidth: Math.floor(width / 2)
                            cellHeight: 54
                            interactive: false
                            clip: true
                            model: recommendedModel

                            delegate: MouseArea {
                                id: recTile
                                width: recGrid.cellWidth
                                height: recGrid.cellHeight
                                visible: index < 6
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.RightButton) {
                                        appContextMenu.openFor(this, root.resolvePinId(model.favoriteId, model.url), recommendedModel, index, model.actionList, false);
                                    } else {
                                        recommendedModel.trigger(index, "", null);
                                        root.expanded = false;
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        width: 30
                                        height: 30
                                        source: model.decoration
                                        active: recTile.containsMouse
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: model.display
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            opacity: recTile.containsMouse ? 1.0 : 0.88
                                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: model.description || i18n("Recently used")
                                            font.pixelSize: 10
                                            opacity: recTile.containsMouse ? 0.78 : 0.60
                                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // View 1: All apps
                    ColumnLayout {
                        spacing: 12

                        SectionHeader {
                            title: i18n("All apps")
                            actionText: i18n("Back")
                            chevron: "‹"
                            chevronLeading: true
                            onActionClicked: root.activeView = 0
                        }

                        PC3.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 18
                            Layout.rightMargin: 18

                            ListView {
                                id: allAppsList
                                clip: true
                                spacing: 2
                                model: rootModel.count > 0 ? rootModel.modelForRow(0) : null

                                delegate: MouseArea {
                                    id: allAppTile
                                    width: allAppsList.width - 12
                                    height: 40
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            appContextMenu.openFor(this, root.resolvePinId(model.favoriteId, model.url), allAppsList.model, index, model.actionList, false);
                                        } else {
                                            allAppsList.model.trigger(index, "", null);
                                            root.expanded = false;
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 12
                                        Kirigami.Icon { width: 24; height: 24; source: model.decoration; active: allAppTile.containsMouse }
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: model.display
                                            font.pixelSize: 12
                                            opacity: allAppTile.containsMouse ? 1.0 : 0.86
                                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // View 2: More Recommended
                    ColumnLayout {
                        spacing: 12

                        SectionHeader {
                            title: i18n("Recommended")
                            actionText: i18n("Back")
                            chevron: "‹"
                            chevronLeading: true
                            onActionClicked: root.activeView = 0
                        }

                        PC3.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 18
                            Layout.rightMargin: 18

                            ListView {
                                id: moreRecList
                                clip: true
                                spacing: 2
                                model: recommendedModel

                                delegate: MouseArea {
                                    id: moreRecTile
                                    width: moreRecList.width - 12
                                    height: 46
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            appContextMenu.openFor(this, root.resolvePinId(model.favoriteId, model.url), recommendedModel, index, model.actionList, false);
                                        } else {
                                            recommendedModel.trigger(index, "", null);
                                            root.expanded = false;
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 12
                                        Kirigami.Icon { width: 28; height: 28; source: model.decoration; active: moreRecTile.containsMouse }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            PC3.Label {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: model.display
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                opacity: moreRecTile.containsMouse ? 1.0 : 0.88
                                                Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                            }
                                            PC3.Label {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: model.description || i18n("Recently used")
                                                font.pixelSize: 10
                                                opacity: moreRecTile.containsMouse ? 0.78 : 0.60
                                                Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // View 3: Live KRunner Search Results
                    ColumnLayout {
                        spacing: 0

                        PC3.ScrollView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 18
                            Layout.rightMargin: 18

                            ListView {
                                id: searchList
                                clip: true
                                spacing: 4
                                model: runnerModel.count > 0 ? runnerModel.modelForRow(0) : null

                                delegate: MouseArea {
                                    id: searchTile
                                    width: searchList.width - 14
                                    height: 42
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            appContextMenu.openFor(this, root.resolvePinId(model.favoriteId, model.url), searchList.model, index, model.actionList, false);
                                        } else {
                                            searchList.model.trigger(index, "", null);
                                            root.expanded = false;
                                        }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 10
                                        Kirigami.Icon { width: 24; height: 24; source: model.decoration; active: searchTile.containsMouse }
                                        PC3.Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: model.display
                                            font.pixelSize: 13
                                            opacity: searchTile.containsMouse ? 1.0 : 0.86
                                            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            FooterBar {
                id: footerBar
                visible: !fullRoot.compactSearch
                kuser: currentUser
                sessionManagement: sessionManager
                bleedLeft: fullRoot.bleedLeft
                bleedRight: fullRoot.bleedRight
                bleedBottom: fullRoot.bleedBottom
                onCloseRequested: root.expanded = false
            }
        }
    }
}
