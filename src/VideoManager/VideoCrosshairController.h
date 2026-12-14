#pragma once

#include <QtCore/QElapsedTimer>
#include <QtCore/QObject>
#include <QtCore/QPointF>
#include <QtCore/QStringList>
#include <QtCore/QTimer>
#include <QtCore/QVariantList>
#include <QtQmlIntegration/QtQmlIntegration>

#include <array>

struct SDL_Joystick;
class VideoSettings;

/// Movable crosshair markers on the video streams (one per stream, stream 0 = first, stream 1 = second).
///
/// The crosshair is a visual marker only. It is moved with the stick of a separate controller (read directly through
/// SDL, independent of QGC's flight joystick, so nothing is sent to the vehicle), or by dragging it in the Fly View.
/// To prevent accidental movement the crosshairs are locked at startup; while locked nothing moves them.
/// Positions are normalized to the video picture: (0,0) top-left, (1,1) bottom-right, (0.5,0.5) center.
class VideoCrosshairController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("")

    Q_PROPERTY(QPointF      position0           READ position0                                  NOTIFY position0Changed)
    Q_PROPERTY(QPointF      position1           READ position1                                  NOTIFY position1Changed)
    /// Stream shown in the large view (set by the Fly View). The controller moves this stream's crosshair.
    Q_PROPERTY(int          largeStream         READ largeStream        WRITE setLargeStream    NOTIFY largeStreamChanged)
    /// Width / height of the video pictures, so vertical and horizontal speed match on screen (set by the Fly View).
    Q_PROPERTY(double       aspectRatio0        MEMBER _aspectRatio0                            NOTIFY aspectRatioChanged)
    Q_PROPERTY(double       aspectRatio1        MEMBER _aspectRatio1                            NOTIFY aspectRatioChanged)
    /// While locked, neither the controller nor the mouse/touch moves the crosshairs. Locked at every start.
    Q_PROPERTY(bool         locked              READ locked             WRITE setLocked         NOTIFY lockedChanged)
    Q_PROPERTY(bool         controllerConnected READ controllerConnected                        NOTIFY controllerConnectedChanged)
    /// Live axis values (-1..1) of the selected controller, for the settings page.
    Q_PROPERTY(QVariantList axisValues          READ axisValues                                 NOTIFY inputStateChanged)

public:
    explicit VideoCrosshairController(VideoSettings *videoSettings, QObject *parent = nullptr);
    ~VideoCrosshairController() override;

    QPointF position0() const { return _positions[0]; }
    QPointF position1() const { return _positions[1]; }
    int largeStream() const { return _largeStream; }
    void setLargeStream(int stream);
    bool locked() const { return _locked; }
    void setLocked(bool locked);
    bool controllerConnected() const { return _joystick != nullptr; }
    QVariantList axisValues() const { return _axisValues; }

    /// Names of the connected controllers, for the settings page.
    Q_INVOKABLE QStringList availableControllers() const;
    /// Set a crosshair position (normalized, clamped to the picture). Ignored while locked.
    Q_INVOKABLE void setPosition(int stream, double x, double y);
    /// Move a crosshair back to the center of the picture. Ignored while locked.
    Q_INVOKABLE void center(int stream);

    /// Shapes a raw axis value (-1..1): deadband (fraction 0..1) removed, then fine control (0..1) applied as a
    /// blend between linear and cubic response. Result -1..1. Separate from SDL so it can be unit tested.
    static double shapeAxis(double value, double deadband, double fineControl);

signals:
    void position0Changed();
    void position1Changed();
    void largeStreamChanged();
    void aspectRatioChanged();
    void lockedChanged();
    void controllerConnectedChanged();
    void inputStateChanged();

private slots:
    void _poll();
    void _updateRunning();

private:
    void _openController();
    void _closeController();
    void _move(int stream, double dxWidth, double dyWidth);
    void _setPositionInternal(int stream, QPointF position);

    VideoSettings *_videoSettings = nullptr;
    QTimer _pollTimer;
    QTimer _reconnectTimer;
    QElapsedTimer _clock;
    qint64 _lastPollMs = 0;

    SDL_Joystick *_joystick = nullptr;
    QString _openedName;

    std::array<QPointF, 2> _positions{QPointF(0.5, 0.5), QPointF(0.5, 0.5)};
    int _largeStream = 0;
    bool _locked = true;
    double _aspectRatio0 = 16.0 / 9.0;
    double _aspectRatio1 = 16.0 / 9.0;

    QVariantList _axisValues;

    static constexpr int kPollIntervalMs = 20;          ///< 50 Hz
    static constexpr int kReconnectIntervalMs = 2000;
};
