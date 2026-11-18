import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Phone ki notification bar mein notifications (bina server ke).
/// Ye tab kaam karti hain jab app chal rahi ho, chahe minimize ho.
/// App poori tarah band ho to push ke liye FCM + Cloud Functions chahiye.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _nextId = 1;

  static const _channel = AndroidNotificationChannel(
    'unipool_rides',
    'Ride updates',
    description: 'Bookings, new rides and cancellations',
    importance: Importance.high,
  );

  /// [askPermission] false rakhein background task mein (wahan dialog nahi
  /// dikh sakta).
  static Future<void> init({bool askPermission = true}) async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_unipool'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(_channel);
    // Android 13+ par user se ijazat
    if (askPermission) await android?.requestNotificationsPermission();
    _ready = true;
  }

  static Future<void> show(String title, String body) async {
    if (!_ready) return;
    await _plugin.show(
      id: _nextId++,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_unipool',
          color: const Color(0xFF0F5132),
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }
}
