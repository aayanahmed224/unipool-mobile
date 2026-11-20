import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Phone ki notification bar mein notifications (bina server ke), aur
/// notification par tap ka rasta ([NotificationRouter]).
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
      onDidReceiveNotificationResponse: (r) =>
          NotificationRouter.fromPayload(r.payload),
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(_channel);
    // Android 13+ par user se ijazat
    if (askPermission) await android?.requestNotificationsPermission();
    _ready = true;

    // App notification se khuli thi (band thi)?
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      NotificationRouter.fromPayload(launch!.notificationResponse?.payload);
    }
  }

  /// [data] tap par kaam aata hai, e.g. {'type': 'chat', 'bookingId': ...}
  static Future<void> show(
    String title,
    String body, {
    Map<String, String> data = const {},
  }) async {
    if (!_ready) return;
    await _plugin.show(
      id: _nextId++,
      title: title,
      body: body,
      payload: data.isEmpty ? null : jsonEncode(data),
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

/// Notification par tap: kahan jaana hai. MainShell [taps] sunta hai.
///   chat    -> us booking ki chat
///   ride    -> ride ki details
///   booking / payment / cancel / riderCancel / trips -> Trips / Bookings
class NotificationRouter {
  static final _taps = StreamController<Map<String, String>>.broadcast();
  static Map<String, String>? _pending;
  static bool _fcmReady = false;

  static Stream<Map<String, String>> get taps => _taps.stream;

  /// MainShell khulne se pehle aaya tap (app band thi)
  static Map<String, String>? takePending() {
    final p = _pending;
    _pending = null;
    return p;
  }

  static void open(Map<String, String> data) {
    if (data.isEmpty) return;
    if (_taps.hasListener) {
      _taps.add(data);
    } else {
      _pending = data;
    }
  }

  static void fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final m = jsonDecode(payload) as Map<String, dynamic>;
      open(m.map((k, v) => MapEntry(k, '$v')));
    } catch (_) {}
  }

  /// FCM push par tap (app background ya band)
  static Future<void> listenToPush() async {
    if (_fcmReady) return;
    _fcmReady = true;
    FirebaseMessaging.onMessageOpenedApp.listen((m) => open(m.data.cast()));
    final first = await FirebaseMessaging.instance.getInitialMessage();
    if (first != null) open(first.data.cast());
  }
}
