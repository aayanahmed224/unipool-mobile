import 'package:flutter/foundation.dart';

import '../user_data.dart';
import 'notification_service.dart';

/// Ride ka waqt hone se pehle reminder (phone khud dikhata hai, app band ho
/// tab bhi; internet ki zaroorat nahi).
///  - Rider: har booked seat ke liye
///  - Driver: apni har khuli ride ke liye
class ReminderService {
  /// Kitni der pehle yaad dilana hai
  static const lead = Duration(minutes: 30);

  /// Ek reminder: kab, kya likhna hai
  static List<Reminder> plan({
    required AppUser user,
    required List<Booking> bookings,
    required Map<String, RidePool> rides,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final out = <Reminder>[];

    bool future(DateTime? when) =>
        when != null && when.subtract(lead).isAfter(t);

    if (user.isDriver) {
      for (final r in rides.values) {
        if (r.driverId != user.uid || r.isCancelled || !future(r.departAt)) {
          continue;
        }
        final riders = bookings
            .where((b) => b.rideId == r.id && !b.isCancelled)
            .length;
        // Koi seat book nahi hui to driver ko yaad dilane ki zaroorat nahi
        if (riders == 0) continue;
        out.add(
          Reminder(
            key: 'ride_${r.id}',
            at: r.departAt!.subtract(lead),
            title: 'Your ride leaves in 30 minutes',
            body:
                '${r.from} to ${r.to} at ${r.time}. $riders rider${riders == 1 ? '' : 's'} booked. Tap I\'m here when you reach the pickup.',
            data: {'type': 'trips'},
          ),
        );
      }
    } else {
      for (final b in bookings) {
        if (b.passengerId != user.uid || b.isCancelled) continue;
        final ride = rides[b.rideId];
        if (ride != null && ride.isCancelled) continue;
        final when = ride?.departAt ?? b.departAt;
        if (!future(when)) continue;
        final driver = b.driverName.isEmpty ? 'your driver' : b.driverName;
        out.add(
          Reminder(
            key: 'booking_${b.id}',
            at: when!.subtract(lead),
            title: 'Your ride is in 30 minutes',
            body:
                '${b.route} with $driver at ${b.time.isEmpty ? clockText(when) : b.time}. Be at the pickup point on time.',
            data: {'type': 'trips'},
          ),
        );
      }
    }
    return out;
  }

  /// Pichli dafa jo lagaya tha. null = abhi tak phone se mila kar nahi dekha
  /// (app start / logout), is liye purane reminders bhi saaf karne hain.
  static String? _last;

  /// Ek waqt mein ek hi sync chale (bookings aur rides dono bulate hain)
  static Future<void> _queue = Future.value();

  /// Phone par lage reminders ko [plan] ke mutabiq karo
  static Future<void> sync({
    required AppUser user,
    required List<Booking> bookings,
    required Map<String, RidePool> rides,
  }) {
    final want = plan(user: user, bookings: bookings, rides: rides);
    return _queue = _queue.then((_) => _apply(want));
  }

  static Future<void> _apply(List<Reminder> want) async {
    final sig = want
        .map((r) => '${r.key}@${r.at.millisecondsSinceEpoch}')
        .join('|');
    if (sig == _last) return;
    try {
      final have = await NotificationService.scheduledReminderIds();
      final keep = {
        for (final r in want) NotificationService.reminderId(r.key),
      };
      final stale = have.difference(keep);
      debugPrint(
        'UniPool reminders: ${want.length} planned, ${stale.length} removed',
      );
      for (final id in stale) {
        await NotificationService.cancel(id);
      }
      for (final r in want) {
        await NotificationService.schedule(
          NotificationService.reminderId(r.key),
          r.at,
          r.title,
          r.body,
          data: r.data,
        );
      }
      _last = sig;
    } catch (e) {
      debugPrint('UniPool reminders failed: $e');
    }
  }

  /// Logout: is account ke reminders hata do
  static Future<void> clear() {
    return _queue = _queue.then((_) async {
      _last = null;
      try {
        for (final id in await NotificationService.scheduledReminderIds()) {
          await NotificationService.cancel(id);
        }
      } catch (_) {}
    });
  }
}

class Reminder {
  final String key;
  final DateTime at;
  final String title;
  final String body;
  final Map<String, String> data;

  const Reminder({
    required this.key,
    required this.at,
    required this.title,
    required this.body,
    this.data = const {},
  });
}
