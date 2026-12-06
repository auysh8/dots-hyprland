pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick

Item {
    id: root

    property bool interactive: false
    property string activeTool: "pen" // "pen", "highlighter", "arrow", "circle", "rect"
    property color activeColor: Appearance.colors.colPrimary
    property real activeWidth: 4
    property bool isDrawing: false

    // Stroke data: array of { tool, points: [{x, y}], color, width, opacity }
    property var strokes: []
    property var redoStack: []
    property var currentPoints: []
    property var dragStart: ({ x: 0, y: 0 })

    readonly property bool hasStrokes: strokes.length > 0
    readonly property bool canUndo: strokes.length > 0
    readonly property bool canRedo: redoStack.length > 0

    onActiveToolChanged: {
        if (root.isDrawing) root.handleRelease()
    }

    function clearAll() {
        root.isDrawing = false
        root.strokes = []
        root.redoStack = []
        root.currentPoints = []
        canvas.requestPaint()
    }

    function undo() {
        if (root.strokes.length === 0) return
        const next = root.strokes.slice(0, -1)
        const removed = root.strokes[root.strokes.length - 1]
        root.redoStack = root.redoStack.concat([removed])
        root.strokes = next
        canvas.requestPaint()
    }

    function redo() {
        if (root.redoStack.length === 0) return
        const restored = root.redoStack[root.redoStack.length - 1]
        root.redoStack = root.redoStack.slice(0, -1)
        root.strokes = root.strokes.concat([restored])
        canvas.requestPaint()
    }

    function buildShapePoints(tool, p0, p1, shiftHeld) {
        let x0 = p0.x, y0 = p0.y
        let x1 = p1.x, y1 = p1.y

        if (shiftHeld && (tool === "rect" || tool === "circle")) {
            const side = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0))
            x1 = x0 + (x1 >= x0 ? side : -side)
            y1 = y0 + (y1 >= y0 ? side : -side)
        }

        if (tool === "rect") {
            return [
                { x: x0, y: y0 },
                { x: x1, y: y0 },
                { x: x1, y: y1 },
                { x: x0, y: y1 },
                { x: x0, y: y0 }
            ]
        }

        if (tool === "circle") {
            const cx = (x0 + x1) / 2
            const cy = (y0 + y1) / 2
            const rx = Math.abs(x1 - x0) / 2
            const ry = Math.abs(y1 - y0) / 2
            const pts = []
            const segs = 48
            for (let i = 0; i <= segs; i++) {
                const a = (i / segs) * Math.PI * 2
                pts.push({ x: cx + Math.cos(a) * rx, y: cy + Math.sin(a) * ry })
            }
            return pts
        }

        if (tool === "arrow") {
            const dx = x1 - x0
            const dy = y1 - y0
            const angle = Math.atan2(dy, dx)
            const headLen = Math.max(14, Math.min(28, Math.hypot(dx, dy) * 0.25))
            const wing1 = {
                x: x1 - headLen * Math.cos(angle - Math.PI / 6),
                y: y1 - headLen * Math.sin(angle - Math.PI / 6)
            }
            const wing2 = {
                x: x1 - headLen * Math.cos(angle + Math.PI / 6),
                y: y1 - headLen * Math.sin(angle + Math.PI / 6)
            }
            return [
                { x: x0, y: y0 },
                { x: x1, y: y1 },
                wing1,
                { x: x1, y: y1 },
                wing2
            ]
        }

        return [p0, p1]
    }

    function drawStroke(ctx, stroke) {
        const pts = stroke.points
        if (!pts || pts.length < 2) return

        ctx.save()
        ctx.globalAlpha = stroke.opacity
        ctx.strokeStyle = stroke.color
        ctx.lineWidth = stroke.width
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        ctx.beginPath()
        ctx.moveTo(pts[0].x, pts[0].y)

        if ((stroke.tool === "pen" || stroke.tool === "highlighter") && pts.length > 2) {
            for (let i = 1; i < pts.length - 1; i++) {
                const mx = (pts[i].x + pts[i + 1].x) / 2
                const my = (pts[i].y + pts[i + 1].y) / 2
                ctx.quadraticCurveTo(pts[i].x, pts[i].y, mx, my)
            }
            const last = pts[pts.length - 1]
            ctx.lineTo(last.x, last.y)
        } else {
            for (let i = 1; i < pts.length; i++) {
                ctx.lineTo(pts[i].x, pts[i].y)
            }
        }

        ctx.stroke()
        ctx.restore()
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            for (let i = 0; i < root.strokes.length; i++) {
                root.drawStroke(ctx, root.strokes[i])
            }

            if (root.isDrawing && root.currentPoints.length >= 2) {
                root.drawStroke(ctx, {
                    tool: root.activeTool,
                    points: root.currentPoints,
                    color: root.activeColor,
                    width: root.activeTool === "highlighter" ? root.activeWidth * 4.5 : root.activeWidth,
                    opacity: root.activeTool === "highlighter" ? 0.36 : 1.0
                })
            }
        }
    }

    function handlePress(mouse) {
        const pt = { x: mouse.x, y: mouse.y }
        root.isDrawing = true
        root.dragStart = pt
        root.currentPoints = [pt]
    }

    function handleMove(mouse) {
        if (!root.isDrawing) return
        if (!(mouse.buttons & Qt.LeftButton)) {
            root.handleRelease()
            return
        }

        const pt = { x: mouse.x, y: mouse.y }

        if (root.activeTool === "pen" || root.activeTool === "highlighter") {
            const last = root.currentPoints[root.currentPoints.length - 1]
            if (!last || Math.hypot(pt.x - last.x, pt.y - last.y) >= 3) {
                root.currentPoints.push(pt)
                canvas.requestPaint()
            }
        } else {
            const shiftHeld = (mouse.modifiers & Qt.ShiftModifier) !== 0
            root.currentPoints = root.buildShapePoints(root.activeTool, root.dragStart, pt, shiftHeld)
            canvas.requestPaint()
        }
    }

    function handleRelease() {
        if (!root.isDrawing) return
        root.isDrawing = false

        if (root.currentPoints.length >= 2) {
            root.strokes = root.strokes.concat([{
                tool: root.activeTool,
                points: root.currentPoints.slice(),
                color: root.activeColor,
                width: root.activeTool === "highlighter" ? root.activeWidth * 4.5 : root.activeWidth,
                opacity: root.activeTool === "highlighter" ? 0.36 : 1.0
            }])
            root.redoStack = []
        }
        root.currentPoints = []
        canvas.requestPaint()
    }
}
