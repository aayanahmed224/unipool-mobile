import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

// getToken()/onTokenRefresh deprecated hain, lekin ye wahi FCM registration
// token dete hain jo FCM HTTP v1 "token" field mein chalta hai (naya
// register() Installation ID deta hai), isliye abhi yahi rakhe hain.
// ignore_for_file: deprecated_member_use

import '../config.dart';
import '../user_data.dart';
import 'notification_service.dart';
import 'social_service.dart';

/// Real push notifications (like WhatsApp): Firebase Cloud Messaging +
/// our Cloudflare Worker (cloudflare/worker.js). Works when the app is
/// closed.
///
/// - Is phone ka FCM token users/{uid}/private/push mein save hota hai
/// - Riders "new-rides" topic subscribe karte hain (nayi ride ki khabar)
/// - Booking / nayi ride / cancel par app Worker ko batati hai, Worker push
///   bhejta hai
class PushService {
  static bool get enabled => pushWorkerUrl.isNotEmpty;

  static final _messaging = FirebaseMessaging.instance;
  static StreamSubscription<String>? _refreshSub;
  static StreamSubscription<RemoteMessage>? _fgSub;
  static String? _token;

  static DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc('push');

  /// Login ke baad: token save, topic subscribe.
  static Future<void> start(AppUser user) async {
    if (!enabled) return;
    try {
      await _messaging.requestPermission();
      _token = await _messaging.getToken();
      if (_token != null) await _saveToken(user.uid, _token!);
      await _refreshSub?.cancel();
      _refreshSub = _messaging.onTokenRefresh.listen((t) {
        _token = t;
        _saveToken(user.uid, t);
      });
      if (user.isDriver) {
        await _messaging.unsubscribeFromTopic('new-rides');
      } else {
        await _messaging.subscribeToTopic('new-rides');
      }
      // App khuli ho to Android FCM notification khud nahi dikhata.
      // Booking / nayi ride / ride cancel ke banner MainShell dikhata hai;
      // baaqi (chat, payment, rider ne seat chhodi) yahan se.
      await _fgSub?.cancel();
      _fgSub = FirebaseMessaging.onMessage.listen((m) {
        final type = m.data['type'];
        if (!const {'chat', 'payment', 'riderCancel'}.contains(type)) return;
        if (type == 'chat' &&
            m.data['bookingId'] == ChatService.openBookingId) {
          return;
        }
        final n = m.notification;
        if (n != null)
          NotificationService.show(
            n.title ?? 'UniPool',
            n.body ?? '',
            data: m.data.map((k, v) => MapEntry(k, '$v')),
          );
      });
    } catch (e) {
      debugPrint('Push setup failed: $e');
    }
  }

  /// Logout se pehle: is phone par is account ki push band.
  static Future<void> stop(String uid) async {
    if (!enabled) return;
    try {
      await _refreshSub?.cancel();
      _refreshSub = null;
      await _fgSub?.cancel();
      _fgSub = null;
      final t = _token ?? await _messaging.getToken();
      if (t != null) {
        await _doc(uid).set({
          'tokens': FieldValue.arrayRemove([t]),
        }, SetOptions(merge: true));
      }
      await _messaging.unsubscribeFromTopic('new-rides');
    } catch (_) {}
  }

  static Future<void> _saveToken(String uid, String token) => _doc(uid).set({
    'tokens': FieldValue.arrayUnion([token]),
  }, SetOptions(merge: true));

  /// Worker ko batao (push bhejna Worker ka kaam). Na pahunche to app ka
  /// kaam nahi rukta.
  static Future<void> notify(String type, Map<String, String> ids) async {
    if (!enabled) return;
    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) return;
      await http
          .post(
            Uri.parse('$pushWorkerUrl/notify'),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'type': type, ...ids}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('Push notify failed: $e');
    }
  }
}
