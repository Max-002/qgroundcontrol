import QtQuick

import QGroundControl
import QGroundControl.Controls

// Renders the second video stream (VideoManager receiver "secondVideo").
// Shown as the top-right inset in the Fly View, or as the large view after swapping.
// Sizing follows the main stream (FlightDisplayViewVideo): aspect ratio + video fit mode.
Item {
    id:     root
    clip:   true

    property bool useSmallFont: true

    // Size of the video picture, centered in this item (used by the crosshair overlay)
    readonly property real contentWidth:  videoContentArea.width
    readonly property real contentHeight: videoContentArea.height

    property bool   _decoding:          QGroundControl.videoManager.secondDecoding
    property double _ar:                QGroundControl.videoManager.secondAspectRatio
    property int    _fitMode:           QGroundControl.settingsManager.videoSettings.videoFit.rawValue
    property bool   _isMode_FIT_WIDTH:  _fitMode === 0
    property bool   _isMode_FIT_HEIGHT: _fitMode === 1
    property bool   _isMode_FILL:       _fitMode === 2
    property bool   _isMode_NO_CROP:    _fitMode === 3

    function _contentWidth() {
        if (_ar != 0.0) {
            if (_isMode_FIT_HEIGHT
                    || (_isMode_FILL && (root.width / root.height < _ar))
                    || (_isMode_NO_CROP && (root.width / root.height > _ar))) {
                return root.height * _ar
            }
        }
        return root.width
    }

    function _contentHeight() {
        if (_ar != 0.0) {
            if (_isMode_FIT_WIDTH
                    || (_isMode_FILL && (root.width / root.height > _ar))
                    || (_isMode_NO_CROP && (root.width / root.height < _ar))) {
                return root.width * (1 / _ar)
            }
        }
        return root.height
    }

    Rectangle {
        anchors.fill:   parent
        color:          "black"
    }

    Image {
        anchors.fill:   parent
        source:         "/res/NoVideoBackground.jpg"
        fillMode:       Image.PreserveAspectCrop
        visible:        !_decoding

        Rectangle {
            anchors.centerIn:   parent
            width:              waitingLabel.contentWidth + ScreenTools.defaultFontPixelHeight
            height:             waitingLabel.contentHeight + ScreenTools.defaultFontPixelHeight
            radius:             ScreenTools.defaultFontPixelWidth / 2
            color:              "black"
            opacity:            0.5
        }

        QGCLabel {
            id:                 waitingLabel
            text:               qsTr("WAITING FOR VIDEO 2")
            font.bold:          true
            color:              "white"
            font.pointSize:     useSmallFont ? ScreenTools.smallFontPointSize : ScreenTools.largeFontPointSize
            anchors.centerIn:   parent
        }
    }

    Item {
        id:                 videoContentArea
        width:              root._contentWidth()
        height:             root._contentHeight()
        anchors.centerIn:   parent

        // objectName must match the receiver name used by VideoManager
        FlightDisplayViewVideoOutput {
            objectName:         "secondVideo"
            anchors.fill:       parent
            visible:            _decoding
            grabOnImageRequest: false
        }
    }
}
