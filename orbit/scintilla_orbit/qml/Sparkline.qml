import QtQuick

// Verlaufskurve (Werte 0–100) mit verlaufender Füllung.
Canvas {
    id: spark
    property var values: []
    property color color: Theme.accent

    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const n = values.length
        if (n < 2)
            return
        const step = width / (n - 1)
        const yOf = v => height - 2 - Math.max(0, Math.min(100, v)) / 100 * (height - 4)
        ctx.beginPath()
        ctx.moveTo(0, yOf(values[0]))
        for (let i = 1; i < n; i++)
            ctx.lineTo(i * step, yOf(values[i]))
        ctx.lineWidth = 2
        ctx.lineJoin = "round"
        ctx.strokeStyle = color
        ctx.stroke()
        ctx.lineTo(width, height)
        ctx.lineTo(0, height)
        ctx.closePath()
        const fill = ctx.createLinearGradient(0, 0, 0, height)
        fill.addColorStop(0, Theme.alpha(color, 0.32))
        fill.addColorStop(1, Theme.alpha(color, 0))
        ctx.fillStyle = fill
        ctx.fill()
    }
}
