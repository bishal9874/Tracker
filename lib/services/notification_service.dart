import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        debugPrint('Notification tapped: ${details.payload}');
      },
    );

    // Create notification channel for Android
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'tracker_alert_channel',
      'Tracker Alerts',
      description: 'Location proximity alerts',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  /// Show a proximity alert notification
  Future<void> showProximityAlert(
    String locationName,
    int distanceMeters,
  ) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'tracker_alert_channel',
          'Tracker Alerts',
          channelDescription: 'Location proximity alerts',
          importance: Importance.max,
          priority: Priority.high,
          ticker: 'Proximity Alert!',
          icon: '@mipmap/ic_launcher',
          enableVibration: true,
          playSound: true,
          fullScreenIntent: true,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
        );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      '📍 Approaching: $locationName',
      'You are ${distanceMeters}m away from $locationName!',
      notificationDetails,
      payload: locationName,
    );
  }

  /// Show a persistent notification for background tracking
  Future<void> showTrackingNotification() async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'tracker_alert_channel',
          'Tracker Alerts',
          channelDescription: 'Location proximity alerts',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
        );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    await _plugin.show(
      0,
      '🔔 Tracker Alert Active',
      'Monitoring your location in the background...',
      notificationDetails,
    );
  }

  /// Cancel tracking notification
  Future<void> cancelTrackingNotification() async {
    await _plugin.cancel(0);
  }
}
