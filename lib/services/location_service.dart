import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../models/alert_location.dart';
import 'notification_service.dart';
import 'sound_service.dart';

/// Service that handles background location tracking and proximity alerts.
///
/// ENTER logic: When user enters radius → play sound + show notification.
/// EXIT logic:  When user exits radius → auto-stop sound (if autoStopOnExit).
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  StreamSubscription<Position>? _positionSubscription;
  Position? _currentPosition;
  bool _isTracking = false;

  // Callbacks
  VoidCallback? onTrackingStateChanged;
  void Function(Position position)? onPositionUpdated;
  void Function(AlertLocation alert)? onAlertTriggered;

  /// Called when user EXITS an alert zone (for UI update if needed)
  void Function(AlertLocation alert)? onAlertExited;

  Position? get currentPosition => _currentPosition;
  bool get isTracking => _isTracking;

  // ────────────── Permissions ──────────────────────────────────────────

  Future<bool> checkAndRequestPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }

    if (permission == LocationPermission.deniedForever) return false;

    // Request "always" for true background tracking
    if (permission == LocationPermission.whileInUse) {
      permission = await Geolocator.requestPermission();
    }

    return true;
  }

  // ────────────── Position ─────────────────────────────────────────────

  Future<Position?> getCurrentPosition() async {
    try {
      final hasPermission = await checkAndRequestPermission();
      if (!hasPermission) return null;

      _currentPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      return _currentPosition;
    } catch (e) {
      debugPrint('Error getting current position: $e');
      return null;
    }
  }

  // ────────────── Tracking ─────────────────────────────────────────────

  Future<void> startTracking(List<AlertLocation> alerts) async {
    if (_isTracking) return;

    final hasPermission = await checkAndRequestPermission();
    if (!hasPermission) return;

    _isTracking = true;
    onTrackingStateChanged?.call();

    final AndroidSettings androidSettings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10, // update every 10 m moved
      forceLocationManager: false,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationText: 'Tracker Alert is monitoring your location',
        notificationTitle: '📍 Tracking Active',
        enableWakeLock: true,
        notificationIcon: AndroidResource(
          name: 'ic_launcher',
          defType: 'mipmap',
        ),
      ),
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: androidSettings).listen(
          (Position position) {
            _currentPosition = position;
            onPositionUpdated?.call(position);
            _checkProximity(position, alerts);
          },
          onError: (error) {
            debugPrint('Location stream error: $error');
          },
        );
  }

  void stopTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _isTracking = false;
    onTrackingStateChanged?.call();

    // Stop sound when tracking is fully stopped
    SoundService.instance.stopSound();
  }

  // ────────────── Proximity logic ──────────────────────────────────────

  /// Called on every GPS update. Handles both ENTER and EXIT events.
  void _checkProximity(Position position, List<AlertLocation> alerts) {
    bool anySoundActive = false;

    for (final alert in alerts) {
      if (!alert.isActive) continue;

      final distance = _calculateDistance(
        position.latitude,
        position.longitude,
        alert.latitude,
        alert.longitude,
      );

      final wasInside = alert.isUserInside;
      final nowInside = distance <= alert.radiusInMeters;

      // ── ENTER event ──────────────────────────────────────────────────
      if (nowInside && !wasInside) {
        alert.isUserInside = true;

        if (!alert.hasTriggered) {
          alert.hasTriggered = true;
          onAlertTriggered?.call(alert);

          NotificationService.instance.showProximityAlert(
            alert.name,
            distance.round(),
          );
          SoundService.instance.playAlertSound();

          debugPrint(
            '🔔 ENTERED radius of "${alert.name}" (${distance.round()} m)',
          );
        } else {
          // Re-entered after reset → trigger again
          alert.hasTriggered = true;
          onAlertTriggered?.call(alert);
          NotificationService.instance.showProximityAlert(
            alert.name,
            distance.round(),
          );
          SoundService.instance.playAlertSound();
        }
      }

      // ── EXIT event ───────────────────────────────────────────────────
      if (!nowInside && wasInside) {
        alert.isUserInside = false;
        debugPrint(
          '📤 EXITED radius of "${alert.name}" (${distance.round()} m)',
        );

        if (alert.autoStopOnExit) {
          SoundService.instance.stopSound();
          onAlertExited?.call(alert);
          debugPrint('🔕 Sound auto-stopped for "${alert.name}"');
        }
      }

      if (nowInside) anySoundActive = true;
    }

    // If user is outside ALL alert zones, stop sound
    if (!anySoundActive && SoundService.instance.isPlaying) {
      SoundService.instance.stopSound();
    }
  }

  // ────────────── Haversine ────────────────────────────────────────────

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(lat1)) *
            cos(_toRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  double _toRadians(double degrees) => degrees * pi / 180;

  void dispose() => stopTracking();
}
