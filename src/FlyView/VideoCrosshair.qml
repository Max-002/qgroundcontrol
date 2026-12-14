import QtQuick
import QtQuick.Shapes

import QGroundControl
import QGroundControl.Controls

// Movable crosshair over one video stream (visual marker only).
// Fill the video container with this item and set contentWidth/contentHeight to the size of the video picture,
// which is centered in the container (as FlightDisplayViewVideo / FlyViewSecondVideo lay it out).
Item {
    id: root

    property int    stream:         0       // 0 = first stream, 1 = second stream
    property real   contentWidth:   width
    property real   contentHeight:  height
    property bool   draggable:      true    // Drag with mouse/touch (off in the small inset, where a click swaps)
    readonly property bool dragging: dragArea.dragging

    property var    _controller:    QGroundControl.videoManager.crosshair
    property var    _settings:      QGroundControl.settingsManager.videoSettings
    property point  _position:      stream === 1 ? _controller.position1 : _controller.position0
    property bool   _controlled:    _controller.largeStream === stream
    property real   _contentX:      (width - contentWidth) / 2
    property real   _contentY:      (height - contentHeight) / 2
    property real   _centerX:       _contentX + (_position.x * contentWidth)
    property real   _centerY:       _contentY + (_position.y * contentHeight)
    // All sizes are exact fractions of the picture height (no rounding), so the crosshair scales smoothly and stays on
    // the same picture point when the video view is resized
    property real   _armLength:     Math.max(6, contentHeight * _settings.crosshairSize.rawValue / 100)
    property real   _gap:           _armLength * 0.3
    property real   _lineWidth:     Math.max(1.5, contentHeight * 0.0028)
    property real   _halfLine:      _lineWidth / 2
    property real   _ringSize:      Math.max(ScreenTools.defaultFontPixelHeight * 2.5, (_armLength + _gap) * 2.4)
    readonly property int holdTimeMs: 1000      // Press-and-hold time before the crosshair can be dragged
    property color  _color:         ["#ffffff", "#00ff00", "#ff2020", "#ffff00", "#00ffff", "#ff00ff"][_settings.crosshairColor.rawValue] ?? "#00ff00"
    property color  _outline:       Qt.rgba(0, 0, 0, 0.7)

    visible: _settings.crosshairEnabled.rawValue && contentWidth > 0 && contentHeight > 0

    Item {
        id:         crosshair
        x:          root._centerX
        y:          root._centerY
        opacity:    root._controlled ? 1.0 : 0.55

        // Arms (left, right, top, bottom) and center dot, each on a dark backing so it stays visible on any video
        Repeater {
            model: [
                [-root._armLength - root._gap, -root._halfLine, root._armLength, root._lineWidth],
                [root._gap,                     -root._halfLine, root._armLength, root._lineWidth],
                [-root._halfLine, -root._armLength - root._gap, root._lineWidth, root._armLength],
                [-root._halfLine, root._gap,                     root._lineWidth, root._armLength],
                [-root._halfLine, -root._halfLine,               root._lineWidth, root._lineWidth]
            ]
            delegate: Item {
                required property var modelData
                x:      modelData[0]
                y:      modelData[1]
                width:  modelData[2]
                height: modelData[3]

                Rectangle {
                    anchors.fill:       parent
                    anchors.margins:    -1
                    color:              root._outline
                    antialiasing:       true
                }
                Rectangle {
                    anchors.fill:   parent
                    color:          root._color
                    antialiasing:   true
                }
            }
        }

        // Hold animation: a ring that fills clockwise during the press-and-hold time
        Shape {
            id:                 holdRing
            width:              root._ringSize
            height:             width
            x:                  -width / 2
            y:                  -height / 2
            visible:            dragArea.holding
            layer.enabled:      true
            layer.samples:      4

            readonly property real _stroke: Math.max(3, Math.round(ScreenTools.defaultFontPixelHeight / 5))
            readonly property real _radius: (width - _stroke) / 2

            ShapePath {     // Track
                strokeColor:    Qt.rgba(0, 0, 0, 0.55)
                strokeWidth:    holdRing._stroke + 2
                fillColor:      "transparent"
                PathAngleArc {
                    centerX: holdRing.width / 2; centerY: holdRing.height / 2
                    radiusX: holdRing._radius;   radiusY: holdRing._radius
                    startAngle: 0;               sweepAngle: 360
                }
            }
            ShapePath {     // Progress
                strokeColor:    root._color
                strokeWidth:    holdRing._stroke
                fillColor:      "transparent"
                capStyle:       ShapePath.RoundCap
                PathAngleArc {
                    centerX: holdRing.width / 2; centerY: holdRing.height / 2
                    radiusX: holdRing._radius;   radiusY: holdRing._radius
                    startAngle: -90;             sweepAngle: 360 * dragArea.holdProgress
                }
            }
        }

        // Shown while the crosshair is grabbed (after press and hold)
        Rectangle {
            width:          root._ringSize
            height:         width
            radius:         width / 2
            x:              -width / 2
            y:              -height / 2
            color:          "transparent"
            border.color:   root._color
            border.width:   2
            visible:        dragArea.dragging
        }

        // Grab area: press and hold the crosshair itself (1 s, ring fills), then drag. A click, a short press or a
        // swipe does nothing, which prevents accidental moves. Only while unlocked and mouse/touch moving is allowed in the settings.
        // Elsewhere clicks go to the video (gimbal / tracking) as before.
        MouseArea {
            id:                     dragArea
            enabled:                root.draggable && root.visible && !root._controller.locked && root._settings.crosshairMouseDrag.rawValue
            width:                  Math.max(ScreenTools.defaultFontPixelHeight * 2.5, (root._armLength + root._gap) * 2)
            height:                 width
            x:                      -width / 2
            y:                      -height / 2
            preventStealing:        true
            pressAndHoldInterval:   root.holdTimeMs
            hoverEnabled:           enabled
            cursorShape:            enabled ? (dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor

            property bool   dragging:       false
            property bool   holding:        false   // Pressed, hold time running
            property real   holdProgress:   0       // 0..1 during the hold time
            property point  _grabOffset
            property point  _pressPos

            function _stopHold() {
                holdAnimation.stop()
                holding = false
                holdProgress = 0
            }

            NumberAnimation {
                id:         holdAnimation
                target:     dragArea
                property:   "holdProgress"
                from:       0
                to:         1
                duration:   root.holdTimeMs
            }

            onPressed: (mouse) => {
                _pressPos = Qt.point(mouse.x, mouse.y)
                holding = true
                holdAnimation.restart()
            }
            onPressAndHold: (mouse) => {
                _stopHold()
                const p = mapToItem(root, mouse.x, mouse.y)
                _grabOffset = Qt.point(p.x - root._centerX, p.y - root._centerY)
                dragging = true
            }
            onPositionChanged: (mouse) => {
                // Moving away during the hold cancels it (Qt also cancels the press-and-hold then)
                if (holding && (Math.abs(mouse.x - _pressPos.x) > Qt.styleHints.startDragDistance
                                || Math.abs(mouse.y - _pressPos.y) > Qt.styleHints.startDragDistance)) {
                    _stopHold()
                }
                if (dragging) {
                    const p = mapToItem(root, mouse.x, mouse.y)
                    root._controller.setPosition(root.stream,
                                                 (p.x - _grabOffset.x - root._contentX) / root.contentWidth,
                                                 (p.y - _grabOffset.y - root._contentY) / root.contentHeight)
                }
            }
            onReleased:         { _stopHold(); dragging = false }
            onCanceled:         { _stopHold(); dragging = false }
            onEnabledChanged:   { _stopHold(); dragging = false }
            onDoubleClicked:    root._controller.center(root.stream)
        }
    }
}
