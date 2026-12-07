import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../user_data.dart';
import 'contact_service.dart';
import 'push_service.dart';

/// Rides aur bookings ka Firestore logic.
///
/// Collections:
///   rides/{rideId}
///   bookings/{rideId}_{passengerUid}  (ek rider ek ride par ek hi seat)
class RideService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _rides =>
      _db.collection('rides');
  static CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');

  /// Real-time stream: saari rides (purani / cancelled bhi, history ke liye).
  /// Screens khud [RidePool.isActive] se filter karti hain.
  static Stream<List<RidePool>> watchRides() => _rides
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(RidePool.fromDoc).toList());

  /// Ride post karta hai; driver ka number aur payment account ride ke
  /// saath private rakhta hai (sirf booked riders dekh sakte hain).
  static Future<String> addRide(
    RidePool ride, {
    String driverPhone = '',
    Map<String, String> payout = const {},
  }) async {
    final ref = await _rides.add(ride.toMap());
    if (driverPhone.isNotEmpty || payout.isNotEmpty) {
      await ContactService.attachToRide(ref.id, driverPhone, payout: payout);
    }
    // Riders ko push (Cloudflare Worker)
    unawaited(PushService.notify('ride', {'rideId': ref.id}));
    return ref.id;
  }

  /// Rider: apni bookings. Driver: uski rides par hone wali bookings.
  /// Newest pehle (client-side sort, taake composite index na chahiye).
  static Stream<List<Booking>> watchBookings(AppUser user) => _bookings
      .where(user.isDriver ? 'driverId' : 'passengerId', isEqualTo: user.uid)
      .snapshots()
      .map((snap) {
        final list = snap.docs.map(Booking.fromDoc).toList();
        list.sort(
          (a, b) => (b.createdAt ?? DateTime(2100)).compareTo(
            a.createdAt ?? DateTime(2100),
          ),
        );
        return list;
      });

  static Stream<Booking?> watchBooking(String id) => _bookings
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Booking.fromDoc(d) : null);

  /// Driver ride cancel karta hai (wajah ke saath). Ride delete nahi hoti
  /// taake history mein rahe; booked riders ko push jata hai.
  static Future<void> cancelRide(RidePool ride, String reason) async {
    await _rides.doc(ride.id).update({
      'status': 'cancelled',
      'cancelReason': reason,
      'cancelledAt': FieldValue.serverTimestamp(),
    });
    unawaited(PushService.notify('cancel', {'rideId': ride.id}));
  }

  /// Driver ride badalta hai. Seats: jitni book hain, utni kam nahi hongi.
  static Future<void> updateRide(
    RidePool ride, {
    required DateTime departAt,
    required String time,
    required int fare,
    required int seatsTotal,
    required List<String> prefs,
  }) async {
    final ref = _rides.doc(ride.id);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final live = RidePool.fromDoc(snap);
      final booked = live.seatsTotal - live.seatsLeft;
      final total = seatsTotal < booked ? booked : seatsTotal;
      tx.update(ref, {
        'departAt': Timestamp.fromDate(departAt),
        'time': time,
        'pricePerSeat': fare,
        'seatsTotal': total,
        'seatsLeft': total - booked,
        'prefs': prefs,
        'editedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static Future<int> countUsers() async {
    final snap = await _db.collection('users').count().get();
    return snap.count ?? 0;
  }

  /// Seat book karta hai. Transaction is liye ke do riders ek saath
  /// aakhri seat book na kar saken. Pehle cancel ki hui seat dobara book
  /// ho sakti hai.
  static Future<void> bookSeat({
    required RidePool ride,
    required AppUser passenger,
    String passengerPhone = '',
    String payMethod = PayMethod.cash,
  }) async {
    if (ride.driverId == passenger.uid) {
      throw const BookingException('This is your own ride.');
    }
    if (ride.womenOnly && passenger.gender != 'female') {
      throw const BookingException(
        'This ride is for women only. Set your gender in Profile if this is a mistake.',
      );
    }
    final rideRef = _rides.doc(ride.id);
    final bookingRef = _bookings.doc('${ride.id}_${passenger.uid}');

    await _db.runTransaction((tx) async {
      final rideSnap = await tx.get(rideRef);
      if (!rideSnap.exists) {
        throw const BookingException('This ride is no longer available.');
      }
      final live = RidePool.fromDoc(rideSnap);
      if (!live.isActive) {
        throw const BookingException('This ride is no longer available.');
      }
      if (live.seatsLeft <= 0) {
        throw const BookingException('Sorry, this ride is full.');
      }
      final bookingSnap = await tx.get(bookingRef);
      if (bookingSnap.exists &&
          (bookingSnap.data()?['status'] ?? 'booked') != 'cancelled') {
        throw const BookingException('You already booked a seat on this ride.');
      }
      // Pichli seat ka refund baqi ho to dobara book karne se wo record na mite
      if (bookingSnap.exists && bookingSnap.data()?['payStatus'] == 'paid') {
        throw const BookingException(
          'Your refund for this ride is still pending. Ask the driver in chat.',
        );
      }

      tx.update(rideRef, {'seatsLeft': live.seatsLeft - 1});
      tx.set(bookingRef, {
        'rideId': ride.id,
        'driverId': ride.driverId,
        'driverName': ride.driverName,
        'passengerId': passenger.uid,
        'passengerName': passenger.name,
        'route': ride.route,
        'time': ride.time,
        if (ride.departAt != null)
          'departAt': Timestamp.fromDate(ride.departAt!),
        'pricePerSeat': ride.pricePerSeat,
        'passengerPhone': passengerPhone,
        'payMethod': payMethod,
        'payStatus': 'unpaid',
        'status': 'booked',
        'cancelledBy': '',
        'cancelReason': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    // Driver ko push (Cloudflare Worker), app band ho tab bhi
    unawaited(
      PushService.notify('booking', {
        'bookingId': '${ride.id}_${passenger.uid}',
      }),
    );
  }

  /// Rider apni seat cancel karta hai: seat wapas ride mein, driver ko push.
  static Future<void> cancelBooking(Booking booking, String reason) async {
    final rideRef = _rides.doc(booking.rideId);
    final bookingRef = _bookings.doc(booking.id);
    await _db.runTransaction((tx) async {
      final rideSnap = await tx.get(rideRef);
      final bSnap = await tx.get(bookingRef);
      if ((bSnap.data()?['status'] ?? 'booked') == 'cancelled') return;
      tx.update(bookingRef, {
        'status': 'cancelled',
        'cancelledBy': 'rider',
        'cancelReason': reason,
      });
      if (rideSnap.exists) {
        final seats = (rideSnap.data()!['seatsLeft'] as num?)?.toInt() ?? 0;
        tx.update(rideRef, {'seatsLeft': seats + 1});
      }
    });
    unawaited(PushService.notify('riderCancel', {'bookingId': booking.id}));
  }

  /// Rider: "maine pay kar diya" (driver ko push jata hai)
  static Future<void> markPaymentSent(Booking b, String method) async {
    await _bookings.doc(b.id).update({
      'payMethod': method,
      'payStatus': 'sent',
    });
    unawaited(PushService.notify('payment', {'bookingId': b.id}));
  }

  /// Driver: cancel hui ride ke paise wapas kar diye (rider ko refund slip)
  static Future<void> markRefunded(Booking b) async {
    await _bookings.doc(b.id).update({
      'payStatus': 'refunded',
      'refundedAt': FieldValue.serverTimestamp(),
    });
    unawaited(PushService.notify('payment', {'bookingId': b.id}));
  }

  /// Driver: "main pickup par pohanch gaya" -> rider ko push (inDrive jaisa).
  /// Ek booking par sirf ek dafa.
  static Future<void> markArrived(Booking b) async {
    if (b.driverArrived) return;
    await _bookings.doc(b.id).update({
      'arrivedAt': FieldValue.serverTimestamp(),
    });
    unawaited(PushService.notify('arrived', {'bookingId': b.id}));
  }

  /// Driver: "paise mil gaye" (rider ko receipt ka push)
  static Future<void> confirmPayment(Booking b) async {
    await _bookings.doc(b.id).update({
      'payStatus': 'paid',
      'paidAt': FieldValue.serverTimestamp(),
    });
    unawaited(PushService.notify('payment', {'bookingId': b.id}));
  }
}

class BookingException implements Exception {
  final String message;
  const BookingException(this.message);

  @override
  String toString() => message;
}
