import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'notification_service.dart';

/// Android jab app ko background mein freeze kar deta hai to live listener
/// ruk jata hai. Ye task Android ke WorkManager se har ~15 minute chalta hai
/// (app band ho tab bhi), Firestore check karta hai aur nayi cheezon ki
/// notification dikhata hai. Bilkul free, server ki zaroorat nahi.
///
/// Kya check hota hai:
///  - driver: uski rides par nayi bookings
///  - student: nayi rides, aur jis ride par seat book thi wo cancel to nahi hui
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await BackgroundCheck.run(test: input?['test'] == true);
    } catch (e) {
      debugPrint('UniPool background check failed: $e');
    }
    return true; // false dene se Android baar baar retry karta hai
  });
}

class BackgroundCheck {
  static const taskName = 'unipool-ride-check';
  static const _lastCheckKey = 'bg_last_check_ms';
  static const _cancelSeenKey = 'bg_cancel_seen';

  /// App start par ek dafa: periodic task register karo.
  static Future<void> register() async {
    await Workmanager().initialize(backgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      taskName,
      taskName,
      frequency: const Duration(minutes: 15),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  /// App minimize hote hi ~1 minute baad ek extra check (periodic wala
  /// 15 min tak intezaar karta hai).
  static Future<void> scheduleSoon() async {
    await Workmanager().registerOneOffTask(
      '$taskName-soon',
      taskName,
      initialDelay: const Duration(minutes: 1),
      existingWorkPolicy: ExistingWorkPolicy.replace,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  /// Sirf testing (debug): ~20 sec baad background check chalao aur
  /// "working" wali notification hamesha dikhao.
  static Future<void> scheduleTest() async {
    await Workmanager().registerOneOffTask(
      '$taskName-test',
      taskName,
      initialDelay: const Duration(seconds: 20),
      existingWorkPolicy: ExistingWorkPolicy.replace,
      inputData: {'test': true},
    );
  }

  /// Khuli app ne jo kuch dikha diya, background dobara na dikhaye.
  static Future<void> markSeenNow({
    Iterable<String> cancelledRideIds = const [],
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastCheckKey, DateTime.now().millisecondsSinceEpoch);
    if (cancelledRideIds.isNotEmpty) {
      final seen = {
        ...?prefs.getStringList(_cancelSeenKey),
        ...cancelledRideIds,
      };
      await prefs.setStringList(_cancelSeenKey, seen.toList());
    }
  }

  static Future<void> run({bool test = false}) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    await Firebase.initializeApp();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; // logged out

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final last = DateTime.fromMillisecondsSinceEpoch(
      prefs.getInt(_lastCheckKey) ?? now.millisecondsSinceEpoch,
    );
    final db = FirebaseFirestore.instance;

    final profile = await db.collection('users').doc(user.uid).get();
    final isDriver = profile.data()?['isDriver'] as bool? ?? false;

    final notes = <(String, String)>[];
    if (test) {
      final t = TimeOfDay.fromDateTime(now);
      notes.add((
        'Background check is working',
        'Checked rides for ${profile.data()?['name'] ?? 'you'} at '
            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}.',
      ));
    }

    if (isDriver) {
      final snap = await db
          .collection('bookings')
          .where('driverId', isEqualTo: user.uid)
          .get();
      for (final d in snap.docs) {
        final data = d.data();
        final created = (data['createdAt'] as Timestamp?)?.toDate();
        if (created == null || !created.isAfter(last)) continue;
        final route = data['route'] as String? ?? 'your ride';
        final time = data['time'] as String? ?? '';
        notes.add((
          '${data['passengerName'] ?? 'A student'} booked a seat',
          time.isEmpty ? route : '$route at $time',
        ));
      }
    } else {
      // Nayi rides
      final rides = await db
          .collection('rides')
          .where('createdAt', isGreaterThan: Timestamp.fromDate(last))
          .get();
      for (final d in rides.docs) {
        final r = d.data();
        notes.add((
          'New ride: ${r['from'] ?? ''} to ${r['to'] ?? ''}',
          '${r['driverName'] ?? 'A driver'} leaves at ${r['time'] ?? ''}. '
              'Rs ${r['pricePerSeat'] ?? ''} per seat.',
        ));
      }

      // Booked rides jo cancel ho gayin
      final seen = {...?prefs.getStringList(_cancelSeenKey)};
      final bookings = await db
          .collection('bookings')
          .where('passengerId', isEqualTo: user.uid)
          .get();
      for (final b in bookings.docs) {
        final rideId = b.data()['rideId'] as String? ?? '';
        if (rideId.isEmpty || seen.contains(rideId)) continue;
        final ride = await db.collection('rides').doc(rideId).get();
        if (!ride.exists) {
          seen.add(rideId);
          notes.add((
            'Ride cancelled',
            '${b.data()['route'] ?? 'A ride you booked'} was cancelled by the driver.',
          ));
        }
      }
      await prefs.setStringList(_cancelSeenKey, seen.toList());
    }

    if (notes.isNotEmpty) {
      await NotificationService.init(askPermission: false);
      // Bahut zyada hon to ek summary
      if (notes.length > 3) {
        await NotificationService.show(
          '${notes.length} updates on UniPool',
          notes.map((n) => n.$1).take(5).join('\n'),
        );
      } else {
        for (final (title, body) in notes) {
          await NotificationService.show(title, body);
        }
      }
    }

    await prefs.setInt(_lastCheckKey, now.millisecondsSinceEpoch);
  }
}
