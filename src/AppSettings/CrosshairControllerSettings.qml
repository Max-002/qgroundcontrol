import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FactControls

// Controller for the video crosshair: picks the controller, shows its live axes (to find the axis numbers)
// and holds the stick settings, as one settings group.
SettingsGroupLayout {
    Layout.fillWidth:       true
    Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 35
    heading:                qsTr("Controller")
    headingDescription:     qsTr("Use a separate controller. It is only used for the crosshair: nothing is sent to the vehicle, and it does not need to be enabled or calibrated in the Joystick setup.")

    property var _controller:   QGroundControl.videoManager.crosshair
    property var _settings:     QGroundControl.settingsManager.videoSettings
    property var _nameFact:     _settings.crosshairJoystick
    property var _names:        []

    function _refresh() {
        var names = _controller.availableControllers()
        // Keep the selected controller in the list while it is unplugged
        if (_nameFact.rawValue !== "" && names.indexOf(_nameFact.rawValue) === -1) {
            names.push(_nameFact.rawValue)
        }
        names.unshift(qsTr("<None>"))
        _names = names
        var index = _nameFact.rawValue === "" ? 0 : _names.indexOf(_nameFact.rawValue)
        controllerCombo.comboBox.currentIndex = index < 0 ? 0 : index
    }

    Component.onCompleted: _refresh()

    RowLayout {
        Layout.fillWidth:   true
        spacing:            ScreenTools.defaultFontPixelWidth

        LabelledComboBox {
            id:                 controllerCombo
            Layout.fillWidth:   true
            label:              qsTr("Controller")
            model:              _names
            onActivated:        (index) => _nameFact.rawValue = (index === 0) ? "" : _names[index]
        }

        QGCButton {
            text:       qsTr("Refresh")
            onClicked:  _refresh()
        }
    }

    QGCLabel {
        Layout.fillWidth:   true
        wrapMode:           Text.WordWrap
        text: {
            if (_nameFact.rawValue === "") {
                return qsTr("No controller selected.")
            }
            return _controller.controllerConnected ? qsTr("Connected.") : qsTr("Not connected. Plug it in; it is picked up automatically.")
        }
    }

    // Live input: move a stick or press a button to see which number it has
    QGCLabel {
        Layout.fillWidth:   true
        wrapMode:           Text.WordWrap
        visible:            _controller.controllerConnected
        text: {
            var axes = []
            for (var i = 0; i < _controller.axisValues.length; i++) {
                axes.push(i + ": " + Number(_controller.axisValues[i]).toFixed(2))
            }
            return qsTr("Live axes (move the stick to find its number)") + ":  " + axes.join("   ")
        }
    }

    // Stick settings: a small stick movement moves the crosshair very slowly for precise positioning,
    // full deflection moves it at the maximum speed
    Repeater {
        model: [ _settings.crosshairAxisX, _settings.crosshairAxisY, _settings.crosshairMaxSpeed, _settings.crosshairDeadband, _settings.crosshairFineControl ]

        delegate: ColumnLayout {
            required property var modelData
            Layout.fillWidth:   true
            spacing:            ScreenTools.defaultFontPixelHeight / 4
            visible:            modelData.userVisible

            LabelledFactTextField {
                Layout.fillWidth:   true
                label:              fact.label
                fact:               modelData
            }

            QGCLabel {
                Layout.fillWidth:   true
                text:               modelData.shortDescription
                visible:            text !== ""
                font.pointSize:     ScreenTools.smallFontPointSize
                wrapMode:           Text.WordWrap
            }
        }
    }

    Repeater {
        model: [ _settings.crosshairInvertX, _settings.crosshairInvertY ]

        delegate: FactCheckBoxSlider {
            required property var modelData
            Layout.fillWidth:   true
            text:               fact.label
            fact:               modelData
            visible:            modelData.userVisible
        }
    }
}
