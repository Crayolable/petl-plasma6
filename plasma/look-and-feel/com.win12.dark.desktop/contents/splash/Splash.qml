import QtQuick

Rectangle {
    id: root
    color: "#060b18"

    property int stage

    Column {
        anchors.centerIn: parent
        spacing: 28

        // Theme logo (same artwork as the taskbar Start button)
        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "images/logo.svg"
            width: 64
            height: 64
            sourceSize.width: 128
            sourceSize.height: 128
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        // Smooth Indeterminate Ring
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 34
            height: 34

            Canvas {
                id: ring
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.lineWidth = 3;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = "#4cc2ff";
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, 13, 0, Math.PI * 1.35);
                    ctx.stroke();
                }

                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 950
                    loops: Animation.Infinite
                    running: true
                }
            }
        }
    }
}
