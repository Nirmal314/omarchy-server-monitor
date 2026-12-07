import QtQuick
import qs.Commons
import qs.Commons as Commons

Rectangle {
    id: root

    required property var samples
    required property string metric
    required property real windowMs
    required property real gapMs
    required property color stroke
    readonly property color ink: Commons.Color.popups.text

    implicitHeight: Style.space(60)
    radius: Style.space(6)
    color: Qt.rgba(ink.r, ink.g, ink.b, 0.055)

    onSamplesChanged: plot.requestPaint()
    onStrokeChanged: plot.requestPaint()
    onInkChanged: plot.requestPaint()
    onWindowMsChanged: plot.requestPaint()
    onGapMsChanged: plot.requestPaint()

    Canvas {
        id: plot
        anchors.fill: parent
        anchors.margins: Style.space(5)

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.lineWidth = 1;
            ctx.strokeStyle = Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.15);
            ctx.beginPath();
            for (let line = 0; line <= 2; line++) {
                const y = 2 + (height - 4) * line / 2;
                ctx.moveTo(0, y);
                ctx.lineTo(width, y);
            }
            ctx.stroke();

            const samples = root.samples;
            if (!samples.length)
                return;
            const latest = samples[samples.length - 1].time;
            const start = latest - root.windowMs;
            let previous = null;
            let endpoint = null;
            ctx.strokeStyle = root.stroke;
            ctx.fillStyle = root.stroke;
            ctx.lineWidth = Style.space(1.5);
            ctx.lineCap = "round";
            ctx.beginPath();
            for (const sample of samples) {
                const value = sample[root.metric];
                if (sample.time < start || value === null) {
                    previous = null;
                    continue;
                }
                const x = 3 + (width - 6) * (sample.time - start) / root.windowMs;
                const y = 2 + (height - 4) * (1 - value / 100);
                if (previous && sample.time - previous.time <= root.gapMs) {
                    // Horizontal control handles keep the curve between the samples.
                    const mid = (x + previous.x) / 2;
                    ctx.bezierCurveTo(mid, previous.y, mid, y, x, y);
                } else {
                    ctx.moveTo(x, y);
                }
                previous = {
                    x: x,
                    y: y,
                    time: sample.time
                };
                endpoint = previous;
            }
            ctx.stroke();
            if (endpoint) {
                ctx.beginPath();
                ctx.arc(endpoint.x, endpoint.y, 2, 0, 2 * Math.PI);
                ctx.fill();
            }
        }
    }
}
