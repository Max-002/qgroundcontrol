#include "VideoCrosshairController.h"
#include "Fact.h"
#include "QGCLoggingCategory.h"
#include "SDLJoystick.h"
#include "VideoSettings.h"

#include <QtCore/QtMath>

#include <SDL3/SDL.h>

QGC_LOGGING_CATEGORY(VideoCrosshairLog, "Video.VideoCrosshairController")

VideoCrosshairController::VideoCrosshairController(VideoSettings *videoSettings, QObject *parent)
    : QObject(parent)
    , _videoSettings(videoSettings)
{
    _clock.start();

    _pollTimer.setInterval(kPollIntervalMs);
    (void) connect(&_pollTimer, &QTimer::timeout, this, &VideoCrosshairController::_poll);

    _reconnectTimer.setInterval(kReconnectIntervalMs);
    (void) connect(&_reconnectTimer, &QTimer::timeout, this, &VideoCrosshairController::_openController);

    (void) connect(_videoSettings->crosshairJoystick(), &Fact::rawValueChanged, this, [this]() {
        _closeController();
        _updateRunning();
    });
    (void) connect(_videoSettings->crosshairEnabled(), &Fact::rawValueChanged, this, &VideoCrosshairController::_updateRunning);

    // SDL is initialized by JoystickManager during startup; start once the event loop runs
    QTimer::singleShot(0, this, &VideoCrosshairController::_updateRunning);
}

VideoCrosshairController::~VideoCrosshairController()
{
    _pollTimer.stop();
    _reconnectTimer.stop();
    _closeController();
}

double VideoCrosshairController::shapeAxis(double value, double deadband, double fineControl)
{
    value = qBound(-1.0, value, 1.0);
    deadband = qBound(0.0, deadband, 0.95);
    fineControl = qBound(0.0, fineControl, 1.0);

    const double magnitude = qAbs(value);
    if (magnitude <= deadband) {
        return 0.0;
    }
    const double scaled = (magnitude - deadband) / (1.0 - deadband);
    // Blend of linear and cubic: small deflections give very slow, precise movement
    const double shaped = (fineControl * scaled * scaled * scaled) + ((1.0 - fineControl) * scaled);
    return (value < 0.0) ? -shaped : shaped;
}

void VideoCrosshairController::setLargeStream(int stream)
{
    stream = (stream == 1) ? 1 : 0;
    if (stream == _largeStream) {
        return;
    }
    _largeStream = stream;
    emit largeStreamChanged();
}

void VideoCrosshairController::setLocked(bool locked)
{
    if (locked == _locked) {
        return;
    }
    _locked = locked;
    emit lockedChanged();
}

void VideoCrosshairController::setPosition(int stream, double x, double y)
{
    if (_locked) {
        return;
    }
    _setPositionInternal(stream, QPointF(x, y));
}

void VideoCrosshairController::center(int stream)
{
    if (_locked) {
        return;
    }
    _setPositionInternal(stream, QPointF(0.5, 0.5));
}

void VideoCrosshairController::_setPositionInternal(int stream, QPointF position)
{
    if ((stream != 0) && (stream != 1)) {
        return;
    }
    position.setX(qBound(0.0, position.x(), 1.0));
    position.setY(qBound(0.0, position.y(), 1.0));
    if (position == _positions[stream]) {
        return;
    }
    _positions[stream] = position;
    if (stream == 0) {
        emit position0Changed();
    } else {
        emit position1Changed();
    }
}

void VideoCrosshairController::_move(int stream, double dxWidth, double dyWidth)
{
    // Movement is expressed in fractions of the picture width for both directions, so the crosshair moves at the
    // same on-screen speed horizontally and vertically: convert the vertical part to fractions of the height.
    const double aspect = (stream == 1) ? _aspectRatio1 : _aspectRatio0;
    const double dy = dyWidth * ((aspect > 0.0) ? aspect : (16.0 / 9.0));
    _setPositionInternal(stream, _positions[stream] + QPointF(dxWidth, dy));
}

QStringList VideoCrosshairController::availableControllers() const
{
    QStringList names;
    if (!SDLJoystick::isInitialized()) {
        return names;
    }
    int count = 0;
    SDL_JoystickID *ids = SDL_GetJoysticks(&count);
    if (ids) {
        for (int i = 0; i < count; i++) {
            const QString name = SDLJoystick::getNameForInstanceId(static_cast<int>(ids[i]));
            if (!name.isEmpty() && !names.contains(name)) {
                names.append(name);
            }
        }
        SDL_free(ids);
    }
    return names;
}

void VideoCrosshairController::_updateRunning()
{
    const bool wanted = !_videoSettings->crosshairJoystick()->rawValue().toString().isEmpty();
    if (!wanted) {
        _pollTimer.stop();
        _reconnectTimer.stop();
        _closeController();
        return;
    }
    if (!_joystick) {
        _openController();
    }
}

void VideoCrosshairController::_openController()
{
    const QString wantedName = _videoSettings->crosshairJoystick()->rawValue().toString();
    if (wantedName.isEmpty() || _joystick || !SDLJoystick::isInitialized()) {
        return;
    }

    int count = 0;
    SDL_JoystickID *ids = SDL_GetJoysticks(&count);
    SDL_JoystickID found = 0;
    if (ids) {
        for (int i = 0; i < count; i++) {
            if (SDLJoystick::getNameForInstanceId(static_cast<int>(ids[i])) == wantedName) {
                found = ids[i];
                break;
            }
        }
        SDL_free(ids);
    }

    if (found != 0) {
        _joystick = SDL_OpenJoystick(found);
        if (!_joystick) {
            qCWarning(VideoCrosshairLog) << "Failed to open controller" << wantedName << SDL_GetError();
        }
    }

    if (_joystick) {
        qCDebug(VideoCrosshairLog) << "Crosshair controller opened:" << wantedName;
        _openedName = wantedName;
        _reconnectTimer.stop();
        _lastPollMs = _clock.elapsed();
        _pollTimer.start();
        emit controllerConnectedChanged();
    } else if (!_reconnectTimer.isActive()) {
        // Not plugged in (yet): keep trying, so a controller connected later is picked up
        _reconnectTimer.start();
    }
}

void VideoCrosshairController::_closeController()
{
    _pollTimer.stop();
    if (_joystick) {
        SDL_CloseJoystick(_joystick);
        _joystick = nullptr;
        _openedName.clear();
        _axisValues.clear();
        emit inputStateChanged();
        emit controllerConnectedChanged();
    }
}

void VideoCrosshairController::_poll()
{
    if (!_joystick) {
        return;
    }

    SDLJoystick::updateJoysticks();

    if (!SDL_JoystickConnected(_joystick)) {
        qCDebug(VideoCrosshairLog) << "Crosshair controller disconnected:" << _openedName;
        _closeController();
        _reconnectTimer.start();
        return;
    }

    const qint64 nowMs = _clock.elapsed();
    const double dt = qBound(0.0, static_cast<double>(nowMs - _lastPollMs) / 1000.0, 0.2);
    _lastPollMs = nowMs;

    // Live axis values for the settings page
    const int axisCount = SDL_GetNumJoystickAxes(_joystick);
    QVariantList axisValues;
    for (int i = 0; i < axisCount; i++) {
        axisValues.append(qRound(SDL_GetJoystickAxis(_joystick, i) / 327.67) / 100.0);
    }
    if (axisValues != _axisValues) {
        _axisValues = axisValues;
        emit inputStateChanged();
    }

    if (_locked || !_videoSettings->crosshairEnabled()->rawValue().toBool()) {
        return;
    }

    const int stream = _largeStream;

    // Analog axes: speed proportional to (shaped) deflection
    const int axisX = _videoSettings->crosshairAxisX()->rawValue().toInt();
    const int axisY = _videoSettings->crosshairAxisY()->rawValue().toInt();
    const double deadband = _videoSettings->crosshairDeadband()->rawValue().toDouble() / 100.0;
    const double fine = _videoSettings->crosshairFineControl()->rawValue().toDouble() / 100.0;
    const double maxSpeed = _videoSettings->crosshairMaxSpeed()->rawValue().toDouble() / 100.0;   // picture widths per second

    double vx = 0.0;
    double vy = 0.0;
    if ((axisX >= 0) && (axisX < axisCount)) {
        vx = shapeAxis(SDL_GetJoystickAxis(_joystick, axisX) / 32767.0, deadband, fine);
        if (_videoSettings->crosshairInvertX()->rawValue().toBool()) {
            vx = -vx;
        }
    }
    if ((axisY >= 0) && (axisY < axisCount)) {
        vy = shapeAxis(SDL_GetJoystickAxis(_joystick, axisY) / 32767.0, deadband, fine);
        if (_videoSettings->crosshairInvertY()->rawValue().toBool()) {
            vy = -vy;
        }
    }
    if ((vx != 0.0) || (vy != 0.0)) {
        _move(stream, vx * maxSpeed * dt, vy * maxSpeed * dt);
    }
}
