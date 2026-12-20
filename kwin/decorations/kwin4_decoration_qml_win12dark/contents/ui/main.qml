import QtQuick
import QtQuick.Effects
import org.kde.kwin.decoration

Decoration {
    id: root
    alpha: true

    DecorationOptions {
        id: options
        deco: decoration
    }

    readonly property bool isSquared: decoration.client.maximized
                                      || decoration.client.maximizedVertically
                                      || decoration.client.maximizedHorizontally
                                      || (decoration.client.adjacentScreenEdges !== 0)
    readonly property int cornerRadius: isSquared ? 0 : 12
    readonly property int titleHeight: 36
    readonly property int shadowPad: isSquared ? 0 : 24
    readonly property color chromeColor: options.titleBarColor
    readonly property color rimColor: decoration.client.active
                                      ? Qt.tint(options.titleBarColor, Qt.rgba(1, 1, 1, 0.12))
                                      : Qt.tint(options.titleBarColor, Qt.rgba(1, 1, 1, 0.07))
    readonly property color glyphColor: options.fontColor

    Component.onCompleted: {
        borders.top = Qt.binding(function() { return root.titleHeight; });
        borders.left = Qt.binding(function() { return root.isSquared ? 0 : 1; });
        borders.right = Qt.binding(function() { return root.isSquared ? 0 : 1; });
        borders.bottom = Qt.binding(function() { return root.isSquared ? 0 : 1; });
        maximizedBorders.top = root.titleHeight;
        maximizedBorders.left = 0;
        maximizedBorders.right = 0;
        maximizedBorders.bottom = 0;
        padding.top = Qt.binding(function() { return root.shadowPad; });
        padding.left = Qt.binding(function() { return root.shadowPad; });
        padding.right = Qt.binding(function() { return root.shadowPad; });
        padding.bottom = Qt.binding(function() { return root.isSquared ? 0 : (root.shadowPad + 4); });
        extendedBorders.top = Qt.binding(function() { return root.isSquared ? 0 : 4; });
        extendedBorders.left = Qt.binding(function() { return root.isSquared ? 0 : 4; });
        extendedBorders.right = Qt.binding(function() { return root.isSquared ? 0 : 4; });
        extendedBorders.bottom = Qt.binding(function() { return root.isSquared ? 0 : 4; });
    }

    // Native KWin Titlebar Hit-Test Rect (must be direct child of root in unpadded frame coordinates,
    // matching aurorae.qml; reserves only a 3px top resize edge so the rest of the titlebar drags cleanly)
    Item {
        id: titleHitRect
        x: root.isSquared ? 0 : root.borders.left
        y: root.isSquared ? 0 : 3
        width: decoration.client.width
        height: root.isSquared ? root.titleHeight : (root.titleHeight - 3)

        Component.onCompleted: {
            decoration.installTitleItem(titleHitRect);
        }
    }

    // Soft Elevation Drop Shadow (floating windows only)
    // Sized to full root (including padding) so MultiEffect never clips or seams at frame edges
    Item {
        id: shadowSource
        anchors.fill: parent
        visible: false

        Rectangle {
            x: root.padding.left + 1
            y: root.padding.top + 1
            width: Math.max(0, root.width - root.padding.left - root.padding.right - 2)
            height: Math.max(0, root.height - root.padding.top - root.padding.bottom - 2)
            topLeftRadius: root.cornerRadius
            topRightRadius: root.cornerRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0
            color: root.chromeColor
        }
    }

    MultiEffect {
        anchors.fill: shadowSource
        source: shadowSource
        visible: !root.isSquared
        autoPaddingEnabled: false
        shadowEnabled: true
        shadowColor: decoration.client.active ? Qt.rgba(0, 0, 0, 0.44) : Qt.rgba(0, 0, 0, 0.24)
        blurMax: 24
        shadowBlur: 0.72
        shadowVerticalOffset: 4
        shadowHorizontalOffset: 0
    }

    // Outer 1px Specular Frame + Rounded Top / Square Bottom Chrome
    Item {
        id: frameContainer
        x: root.padding.left
        y: root.padding.top
        width: root.width - root.padding.left - root.padding.right
        height: root.height - root.padding.top - root.padding.bottom

        // Top Titlebar Rim Shell + 1px Inset Fill (keeps client interior transparent for blurred apps)
        Rectangle {
            id: rimShell
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.titleHeight
            topLeftRadius: root.cornerRadius
            topRightRadius: root.cornerRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0
            color: root.isSquared ? root.chromeColor : root.rimColor
            antialiasing: true

            Rectangle {
                id: titleClip
                anchors.fill: parent
                anchors.topMargin: root.isSquared ? 0 : 1
                anchors.leftMargin: root.isSquared ? 0 : 1
                anchors.rightMargin: root.isSquared ? 0 : 1
                topLeftRadius: root.isSquared ? 0 : Math.max(0, root.cornerRadius - 1)
                topRightRadius: root.isSquared ? 0 : Math.max(0, root.cornerRadius - 1)
                bottomLeftRadius: 0
                bottomRightRadius: 0
                color: root.chromeColor
                antialiasing: true
            }
        }

        // Crisp Integer-Snapped 1px Side & Bottom Borders (antialiasing: false prevents fractional-DPI fading/gaps)
        Rectangle {
            visible: !root.isSquared
            x: 0
            y: root.titleHeight
            width: 1
            height: Math.max(0, parent.height - root.titleHeight)
            color: root.rimColor
            antialiasing: false
        }
        Rectangle {
            visible: !root.isSquared
            x: Math.max(0, parent.width - 1)
            y: root.titleHeight
            width: 1
            height: Math.max(0, parent.height - root.titleHeight)
            color: root.rimColor
            antialiasing: false
        }
        Rectangle {
            visible: !root.isSquared
            x: 0
            y: Math.max(0, parent.height - 1)
            width: parent.width
            height: 1
            color: root.rimColor
            antialiasing: false
        }

        // Visual Titlebar Anchor Row (for button groups & caption inside frameContainer)
        Item {
            id: titleRow
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.titleHeight
        }

        ButtonGroup {
            id: leftButtonGroup
            z: 10
            height: 20
            spacing: 4
            explicitSpacer: 20
            buttons: options.titleButtonsLeft
            menuButton: menuBtnComponent
            appMenuButton: menuBtnComponent
            minimizeButton: minBtnComponent
            maximizeButton: maxBtnComponent
            closeButton: closeBtnComponent
            anchors {
                top: titleRow.top
                topMargin: 8
                left: titleRow.left
                leftMargin: 12
            }
        }

        Text {
            id: caption
            text: decoration.client.caption
            textFormat: Text.PlainText
            color: root.glyphColor
            font: options.titleFont
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            renderType: Text.NativeRendering
            anchors {
                top: titleRow.top
                bottom: titleRow.bottom
                left: leftButtonGroup.right
                right: rightButtonGroup.left
                leftMargin: 8
                rightMargin: 8
            }
        }

        ButtonGroup {
            id: rightButtonGroup
            z: 10
            height: 20
            spacing: 4
            explicitSpacer: 20
            buttons: options.titleButtonsRight
            menuButton: menuBtnComponent
            appMenuButton: menuBtnComponent
            minimizeButton: minBtnComponent
            maximizeButton: maxBtnComponent
            closeButton: closeBtnComponent
            anchors {
                top: titleRow.top
                topMargin: 8
                right: titleRow.right
                rightMargin: 8
            }
        }
    }

    // Window App Icon Button (Native MenuButton, 20x20)
    Component {
        id: menuBtnComponent
        MenuButton {
            width: 20
            height: 20
        }
    }

    // Minimize Button (Native DecorationButton, 32x20)
    Component {
        id: minBtnComponent
        DecorationButton {
            id: btn
            buttonType: DecorationOptions.DecorationButtonMinimize
            width: 32
            height: 20
            Rectangle {
                anchors.fill: parent
                radius: 4
                color: btn.pressed ? Qt.rgba(1, 1, 1, 0.06)
                     : (btn.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                Rectangle {
                    anchors.centerIn: parent
                    width: 10
                    height: 1.3
                    radius: 0.65
                    color: root.glyphColor
                }
            }
        }
    }

    // Maximize / Restore Button (Native DecorationButton, 32x20)
    Component {
        id: maxBtnComponent
        DecorationButton {
            id: btn
            buttonType: DecorationOptions.DecorationButtonMaximizeRestore
            width: 32
            height: 20
            Rectangle {
                anchors.fill: parent
                radius: 4
                color: btn.pressed ? Qt.rgba(1, 1, 1, 0.06)
                     : (btn.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                Rectangle {
                    anchors.centerIn: parent
                    width: decoration.client.maximized ? 8 : 9.5
                    height: decoration.client.maximized ? 8 : 9.5
                    radius: 1.6
                    color: "transparent"
                    border.width: 1.25
                    border.color: root.glyphColor
                }
            }
        }
    }

    // Close Button (Native DecorationButton, 32x20, #C42B1C red hover)
    Component {
        id: closeBtnComponent
        DecorationButton {
            id: btn
            buttonType: DecorationOptions.DecorationButtonClose
            width: 32
            height: 20
            Rectangle {
                anchors.fill: parent
                radius: 4
                color: btn.pressed ? "#b12618"
                     : (btn.hovered ? "#c42b1c" : "transparent")
                Item {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12
                        height: 1.3
                        radius: 0.65
                        rotation: 45
                        color: (btn.hovered || btn.pressed) ? "#ffffff" : root.glyphColor
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12
                        height: 1.3
                        radius: 0.65
                        rotation: -45
                        color: (btn.hovered || btn.pressed) ? "#ffffff" : root.glyphColor
                    }
                }
            }
        }
    }
}
