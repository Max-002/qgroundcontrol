import QtQuick

import QGroundControl
import QGroundControl.Controls

Item {
    id: _root

    property Item pipView
    property Item pipState: videoPipState
    property real topInset:     0   // Space taken by the toolbar at the top of the full window
    property real insetMargin:  ScreenTools.defaultFontPixelWidth * 0.75

    // Bottom y (in this item's coordinates) of the top-right second stream inset, 0 if not shown.
    // FlyView uses this to push the top-right widgets below the inset.
    readonly property real topRightInsetBottom: _showInset ? secondInsetFrame.y + secondInsetFrame.height : 0

    readonly property string _secondIsMainSettingsKey:  "SecondVideoIsMain"
    readonly property string _secondInsetExpandedKey:   "IsSecondVideoPipVisible"

    property bool _hasSecondVideo:  QGroundControl.videoManager.hasSecondVideo
    property bool _isFull:          pipState.state === pipState.fullState
    property bool _secondIsMain:    QGroundControl.loadBoolGlobalSetting(_secondIsMainSettingsKey, false)
    property bool _secondBig:       _hasSecondVideo && _secondIsMain    // Second stream is the large view
    property bool _showInset:       _hasSecondVideo && _isFull          // Inset only while the video is the large view (map is in bottom-left PiP)
    property bool _insetExpanded:   QGroundControl.loadBoolGlobalSetting(_secondInsetExpandedKey, true)
    property bool _insetVisible:    _showInset && _insetExpanded
    property real _insetSize:       width * 0.2
    property real _insetMaxSize:    0.75    // Percentage of width
    property real _insetMinSize:    0.10

    function _swapVideos() {
        _secondIsMain = !_secondIsMain
        QGroundControl.saveBoolGlobalSetting(_secondIsMainSettingsKey, _secondIsMain)
    }

    function _setInsetExpanded(expanded) {
        _insetExpanded = expanded
        QGroundControl.saveBoolGlobalSetting(_secondInsetExpandedKey, expanded)
    }

    // Keep inset size within limits when the window is resized
    onWidthChanged: {
        if (_insetSize > width * _insetMaxSize) {
            _insetSize = width * _insetMaxSize
        } else if (_insetSize < width * _insetMinSize) {
            _insetSize = width * _insetMinSize
        }
    }

    PipState {
        id:         videoPipState
        pipView:    _root.pipView
        isDark:     true

        onWindowAboutToOpen: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onWindowAboutToClose: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onStateChanged: {
            if (pipState.state !== pipState.fullState) {
                QGroundControl.videoManager.fullScreen = false
            }
        }
    }

    // Crosshair: the controller moves the crosshair of the large view, and needs each picture's aspect ratio
    Binding {
        target:     QGroundControl.videoManager.crosshair
        property:   "largeStream"
        value:      _secondBig ? 1 : 0
    }
    Binding {
        target:     QGroundControl.videoManager.crosshair
        property:   "aspectRatio0"
        value:      QGroundControl.videoManager.aspectRatio
    }
    Binding {
        target:     QGroundControl.videoManager.crosshair
        property:   "aspectRatio1"
        value:      QGroundControl.videoManager.secondAspectRatio
    }

    Timer {
        id:           videoStartDelay
        interval:     2000;
        running:      false
        repeat:       false
        onTriggered:  QGroundControl.videoManager.startVideo()
    }

    //-- Main (first) video stream. Fills this item, or sits in the top-right inset when swapped.
    Item {
        id:         primaryContainer
        x:          isBig ? 0 : secondInsetFrame.x
        y:          isBig ? 0 : secondInsetFrame.y
        width:      isBig ? _root.width  : secondInsetFrame.width
        height:     isBig ? _root.height : secondInsetFrame.height
        z:          isBig ? 0 : 1
        visible:    isBig || _insetVisible
        clip:       true

        property bool isBig: !_secondBig

        //-- Video Streaming
        FlightDisplayViewVideo {
            id:             videoStreaming
            anchors.fill:   parent
            useSmallFont:   !_root._isFull || !primaryContainer.isBig
            visible:        QGroundControl.videoManager.isStreamSource || QGroundControl.videoManager.isUvc
        }

        OnScreenGimbalController {
            id:                      onScreenGimbalController
            anchors.fill:            parent
            cameraTrackingEnabled:   !!(videoStreaming._camera && videoStreaming._camera.trackingEnabled)
        }

        OnScreenCameraTrackingController {
            id:                      cameraTrackingController
            anchors.fill:            parent
            camera:                  videoStreaming._camera
            videoWidth:              videoStreaming.getWidth()
            videoHeight:             videoStreaming.getHeight()
        }

        MouseArea {
            id:                         flyViewVideoMouseArea
            anchors.fill:               parent
            enabled:                    pipState.state === pipState.fullState && primaryContainer.isBig

            property real _pressX:      0
            property real _pressY:      0
            property bool _dragging:    false
            property bool _doubleClicked: false
            readonly property real _dragThreshold: 10

            // Defer single-click handling so a double-click (fullscreen toggle) doesn't also
            // fire an unintended gimbal click-to-point/tracking command on its first click.
            Timer {
                id:         singleClickTimer
                interval:   Qt.styleHints.mouseDoubleClickInterval
                repeat:     false

                property real clickX: 0
                property real clickY: 0

                onTriggered: {
                    onScreenGimbalController.mouseClicked(clickX, clickY)
                    cameraTrackingController.mouseClicked(clickX, clickY)
                }
            }

            onDoubleClicked: {
                // Fires on the second press of a double-click. The second release still emits
                // onReleased, so flag it to prevent re-arming the single-click timer.
                _doubleClicked = true
                singleClickTimer.stop()
                QGroundControl.videoManager.fullScreen = !QGroundControl.videoManager.fullScreen
            }

            onPressed: (mouse) => {
                _pressX = mouse.x
                _pressY = mouse.y
                _dragging = false
                // Clear any stale flag (e.g. double-click followed by drag releases through the
                // drag branch without consuming it). Safe: pressed is emitted before doubleClicked.
                _doubleClicked = false
            }

            onPositionChanged: (mouse) => {
                if (!_dragging && (Math.abs(mouse.x - _pressX) >= _dragThreshold || Math.abs(mouse.y - _pressY) >= _dragThreshold)) {
                    _dragging = true
                    onScreenGimbalController.mouseDragStart(_pressX, _pressY)
                    cameraTrackingController.mouseDragStart(_pressX, _pressY)
                }
                if (_dragging) {
                    onScreenGimbalController.mouseDragPositionChanged(mouse.x, mouse.y)
                    cameraTrackingController.mouseDragPositionChanged(mouse.x, mouse.y)
                }
            }

            onReleased: (mouse) => {
                if (_dragging) {
                    onScreenGimbalController.mouseDragEnd()
                    cameraTrackingController.mouseDragEnd(mouse.x, mouse.y)
                } else if (_doubleClicked) {
                    // Second release of a double-click - fullscreen toggle already handled
                    _doubleClicked = false
                } else {
                    singleClickTimer.clickX = mouse.x
                    singleClickTimer.clickY = mouse.y
                    singleClickTimer.restart()
                }
                _dragging = false
            }
        }

        ProximityRadarVideoView{
            anchors.fill:   parent
            vehicle:        QGroundControl.multiVehicleManager.activeVehicle
            visible:        primaryContainer.isBig
        }

        ObstacleDistanceOverlayVideo {
            id:         obstacleDistance
            showText:   pipState.state === pipState.fullState && primaryContainer.isBig
        }

        // Movable crosshair (declared last so grabbing it wins over the gimbal click/drag area)
        VideoCrosshair {
            anchors.fill:   parent
            stream:         0
            contentWidth:   videoStreaming.getWidth()
            contentHeight:  videoStreaming.getHeight()
            draggable:      primaryContainer.isBig && _root._isFull
        }
    }

    //-- Second video stream. Sits in the top-right inset, or fills this item when swapped.
    Item {
        id:         secondaryContainer
        x:          isBig ? 0 : secondInsetFrame.x
        y:          isBig ? 0 : secondInsetFrame.y
        width:      isBig ? _root.width  : secondInsetFrame.width
        height:     isBig ? _root.height : secondInsetFrame.height
        z:          isBig ? 0 : 1
        visible:    _hasSecondVideo && (isBig || _insetVisible)
        clip:       true

        property bool isBig: _secondBig

        FlyViewSecondVideo {
            id:             secondVideo
            anchors.fill:   parent
            useSmallFont:   !_root._isFull || !secondaryContainer.isBig
        }

        // Double-click toggles full screen, same as the main stream
        MouseArea {
            anchors.fill:       parent
            enabled:            secondaryContainer.isBig && _root._isFull
            onDoubleClicked:    QGroundControl.videoManager.fullScreen = !QGroundControl.videoManager.fullScreen
        }

        VideoCrosshair {
            anchors.fill:   parent
            stream:         1
            contentWidth:   secondVideo.contentWidth
            contentHeight:  secondVideo.contentHeight
            draggable:      secondaryContainer.isBig && _root._isFull
        }
    }

    //-- Top-right inset: click to swap, drag the corner to resize, hide/show (same behavior as the map PiP)
    Item {
        id:                     secondInsetFrame
        anchors.top:            parent.top
        anchors.right:          parent.right
        anchors.topMargin:      _root.topInset
        anchors.rightMargin:    _root.insetMargin
        width:                  _insetExpanded ? _insetSize : showInsetButton.width
        height:                 _insetExpanded ? _insetSize * (9/16) : showInsetButton.height
        visible:                _showInset
        z:                      2

        MouseArea {
            id:                 insetMouseArea
            anchors.fill:       parent
            enabled:            _insetExpanded
            preventStealing:    true
            hoverEnabled:       true
            onClicked:          _root._swapVideos()
        }

        // Resize handle in the bottom-left corner (opposite of the anchored top-right corner)
        Image {
            id:                 insetResizeIcon
            source:             "/qmlimages/pipResize.svg"
            fillMode:           Image.PreserveAspectFit
            mipmap:             true
            rotation:           180
            anchors.left:       parent.left
            anchors.bottom:     parent.bottom
            visible:            _insetExpanded && (ScreenTools.isMobile || insetMouseArea.containsMouse || insetResize.containsMouse || insetResize.pressed)
            height:             ScreenTools.defaultFontPixelHeight * 2.5
            width:              ScreenTools.defaultFontPixelHeight * 2.5
            sourceSize.height:  height
        }

        MouseArea {
            id:                 insetResize
            anchors.fill:       insetResizeIcon
            enabled:            _insetExpanded
            preventStealing:    true
            hoverEnabled:       true
            cursorShape:        Qt.PointingHandCursor

            property real initialRootX: 0
            property real initialWidth: 0

            onPressed: (mouse) => {
                initialRootX = mapToItem(_root, mouse.x, mouse.y).x
                initialWidth = _root._insetSize
            }

            onPositionChanged: (mouse) => {
                if (pressed) {
                    // The inset is anchored at the right edge, so dragging to the left makes it larger
                    const rootX = mapToItem(_root, mouse.x, mouse.y).x
                    const newWidth = initialWidth - (rootX - initialRootX)
                    if (newWidth < _root.width * _insetMaxSize && newWidth > _root.width * _insetMinSize) {
                        _root._insetSize = newWidth
                    }
                }
            }
        }

        // Hide the inset
        Image {
            source:             "/qmlimages/pipHide.svg"
            mipmap:             true
            fillMode:           Image.PreserveAspectFit
            rotation:           180
            anchors.right:      parent.right
            anchors.top:        parent.top
            visible:            _insetExpanded && (ScreenTools.isMobile || insetMouseArea.containsMouse || hideInsetMouseArea.containsMouse)
            height:             ScreenTools.defaultFontPixelHeight * 2.5
            width:              ScreenTools.defaultFontPixelHeight * 2.5
            sourceSize.height:  height

            MouseArea {
                id:             hideInsetMouseArea
                anchors.fill:   parent
                hoverEnabled:   true
                onClicked:      _root._setInsetExpanded(false)
            }
        }

        // Show the inset again
        Rectangle {
            id:                 showInsetButton
            anchors.right:      parent.right
            anchors.top:        parent.top
            height:             ScreenTools.defaultFontPixelHeight * 2
            width:              ScreenTools.defaultFontPixelHeight * 2
            radius:             ScreenTools.defaultFontPixelHeight / 3
            visible:            !_insetExpanded
            color:              Qt.rgba(0,0,0,0.75)

            Image {
                width:              parent.width  * 0.75
                height:             parent.height * 0.75
                sourceSize.height:  height
                source:             "/res/buttonRight.svg"
                mipmap:             true
                fillMode:           Image.PreserveAspectFit
                rotation:           180
                anchors.centerIn:   parent
            }

            MouseArea {
                anchors.fill:   parent
                onClicked:      _root._setInsetExpanded(true)
            }
        }
    }

    //-- Crosshair lock: while locked, neither the controller nor the mouse/touch moves the crosshairs
    Rectangle {
        id:                         crosshairLockButton
        anchors.horizontalCenter:   parent.horizontalCenter
        anchors.bottom:             parent.bottom
        anchors.bottomMargin:       _root.insetMargin
        width:                      lockRow.width + ScreenTools.defaultFontPixelWidth * 2
        height:                     ScreenTools.defaultFontPixelHeight * 2
        radius:                     ScreenTools.defaultFontPixelHeight / 3
        color:                      _crosshairLocked ? Qt.rgba(0, 0, 0, 0.6) : Qt.rgba(0.8, 0.45, 0, 0.85)
        visible:                    QGroundControl.settingsManager.videoSettings.crosshairEnabled.rawValue && _root._isFull
        z:                          3

        property bool _crosshairLocked: QGroundControl.videoManager.crosshair.locked

        Row {
            id:                 lockRow
            anchors.centerIn:   parent
            spacing:            ScreenTools.defaultFontPixelWidth / 2

            QGCColoredImage {
                anchors.verticalCenter: parent.verticalCenter
                width:                  ScreenTools.defaultFontPixelHeight * 1.2
                height:                 width
                sourceSize.height:      height
                source:                 crosshairLockButton._crosshairLocked ? "qrc:/InstrumentValueIcons/lock-closed.svg" : "qrc:/InstrumentValueIcons/lock-open.svg"
                color:                  "white"
                fillMode:               Image.PreserveAspectFit
            }

            QGCLabel {
                anchors.verticalCenter: parent.verticalCenter
                text:                   crosshairLockButton._crosshairLocked ? qsTr("Crosshair locked") : qsTr("Crosshair unlocked")
                color:                  "white"
            }
        }

        MouseArea {
            anchors.fill:   parent
            onClicked:      QGroundControl.videoManager.crosshair.locked = !QGroundControl.videoManager.crosshair.locked
        }
    }

    QGCLabel {
        text:               qsTr("Double-click to exit full screen")
        font.pointSize:     ScreenTools.largeFontPointSize
        visible:            QGroundControl.videoManager.fullScreen
        anchors.centerIn:   parent
        z:                  3

        onVisibleChanged: {
            if (visible) {
                labelAnimation.start()
            }
        }

        PropertyAnimation on opacity {
            id: labelAnimation
            duration: 10000
            from: 1.0
            to: 0.0
            easing.type: Easing.InExpo
        }
    }
}
