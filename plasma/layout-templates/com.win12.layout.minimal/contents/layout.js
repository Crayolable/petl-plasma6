// Win12 Minimal Floating Island Taskbar (non-stretched, auto-sizing, centered)
var panel = new Panel();
panel.location = "bottom";
panel.height = 56;
panel.floating = true;
panel.hiding = "dodgewindows";
panel.opacity = "translucent";
panel.alignment = "center";
panel.lengthMode = "fit";

function appExists(id) {
    if (!id || id.length === 0) return false;
    return (typeof applicationExists === "function") ? applicationExists(id) : false;
}

function resolveDefaultBrowserId() {
    if (typeof defaultApplication === "function") {
        var defBrowser = defaultApplication("browser", true);
        if (defBrowser && defBrowser.length > 0) {
            if (defBrowser.charAt(0) === "!") {
                defBrowser = defBrowser.slice(1);
            }
            var slashIdx = defBrowser.lastIndexOf("/");
            if (slashIdx >= 0) {
                defBrowser = defBrowser.slice(slashIdx + 1);
            }
            if (appExists(defBrowser)) {
                return defBrowser;
            }
            if (defBrowser.indexOf(".desktop") === -1 && appExists(defBrowser + ".desktop")) {
                return defBrowser + ".desktop";
            }
        }
    }
    var browserCandidates = [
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
    ];
    for (var i = 0; i < browserCandidates.length; i++) {
        if (appExists(browserCandidates[i])) {
            return browserCandidates[i];
        }
    }
    return "";
}

var verifiedPins = [];
function pushVerifiedPin(id) {
    if (id && verifiedPins.indexOf(id) === -1 && appExists(id)) {
        verifiedPins.push(id);
    }
}

pushVerifiedPin(resolveDefaultBrowserId());
pushVerifiedPin("org.kde.dolphin.desktop");
pushVerifiedPin("org.kde.konsole.desktop");
pushVerifiedPin("io.github.kolunmi.Bazaar.desktop");

var verifiedTaskLaunchers = [];
for (var k = 0; k < verifiedPins.length; k++) {
    verifiedTaskLaunchers.push("applications:" + verifiedPins[k]);
}

// Left: Start Menu + Search + Task View + Pinned/Running Apps
var startMenu = panel.addWidget("com.win12.startmenu");
startMenu.globalShortcut = "Alt+F1";
startMenu.currentConfigGroup = ["General"];
startMenu.writeConfig("pinnedApps", verifiedPins);
startMenu.writeConfig("pinsInitialized", true);

panel.addWidget("com.win12.searchpill");
panel.addWidget("com.win12.taskview");

var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("iconSpacing", 1);
tasks.writeConfig("fill", false);
tasks.writeConfig("groupingStrategy", 1);
tasks.writeConfig("minimizeActiveTaskOnClick", true);
tasks.writeConfig("middleClickAction", 2);
tasks.writeConfig("wheelEnabled", false);
tasks.writeConfig("launchers", verifiedTaskLaunchers);

// Subtle separation between Apps and System Tray
var midSpacer = panel.addWidget("org.kde.plasma.panelspacer");
midSpacer.currentConfigGroup = ["General"];
midSpacer.writeConfig("expanding", false);
midSpacer.writeConfig("length", 18);

// Right: System Tray + Show Desktop + 12px spacer + Stacked Clock & Date
var tray = panel.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
tray.writeConfig("scaleIconsToFit", false);
tray.writeConfig("iconSpacing", 1);
panel.addWidget("com.win12.showdesktop");

var trayClockSpacer = panel.addWidget("org.kde.plasma.panelspacer");
trayClockSpacer.currentConfigGroup = ["General"];
trayClockSpacer.writeConfig("expanding", false);
trayClockSpacer.writeConfig("length", 12);

var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontSize", 12);
clock.writeConfig("fontWeight", 600);
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", "BelowTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "ddd, MMMM d");
