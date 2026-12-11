import QtQuick

import QGroundControl
import QGroundControl.Controls

// Renders the second video stream (VideoManager receiver "secondVideo").
// Shown as the top-right inset in the Fly View, or as the large view after swapping.
Item {
    id:     root
    clip:   true

    property bool useSmallFont: true

    property bool _decoding: QGroundControl.videoManager.secondDecoding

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

    // objectName must match the receiver name used by VideoManager
    FlightDisplayViewVideoOutput {
        objectName:         "secondVideo"
        anchors.fill:       parent
        visible:            _decoding
        grabOnImageRequest: false
    }
}
