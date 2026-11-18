import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../user_data.dart';
import 'contact_service.dart';
import 'push_service.dart';

/// Rides aur bookings ka Firestore logic.
///
/// Collections:
///   rides/{rideId}
///   bookings/{rideId}_{passengerUid}  (ek student ek ride par ek hi seat)
class RideService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _rides =>
      _db.collection('rides');
  static CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');

  /// Real-time stream: koi bhi ride add/delete/book ho to UI khud update.
  static Stream<List<RidePool>> watchRides() => _rides
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(RidePool.fromDoc).toList());

  /// Ride post karta hai; driver ka number ho to ride ke saath private
  /// rakhta hai (sirf booked riders dekh sakte hain).
  static Future<String> addRide(
    RidePool ride, {
    String driverPhone = '',
  }) async {
    final ref = await _rides.add(ride.toMap());
    if (driverPhone.isNotEmpty) {
      await ContactService.attachToRide(ref.id, driverPhone);
    }
    // Riders ko push (Cloudflare Worker)
    unawaited(PushService.notify('ride', {'rideId': ref.id}));
    return ref.id;
  }

  /// Student: apni bookings. Driver: uski rides par hone wali bookings.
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

  static Future<void> deleteRide(String rideId) => _rides.doc(rideId).delete();

  static Future<int> countUsers() async {
    final snap = await _db.collection('users').count().get();
    return snap.count ?? 0;
  }

  /// Seat book karta hai. Transaction is liye ke do students ek saath
  /// aakhri seat book na kar saken.
  static Future<void> bookSeat({
    required RidePool ride,
    required AppUser passenger,
    String passengerPhone = '',
  }) {
    final rideRef = _rides.doc(ride.id);
    final bookingRef = _bookings.doc('${ride.id}_${passenger.uid}');

    return _db.runTransaction((tx) async {
      final rideSnap = await tx.get(rideRef);
      if (!rideSnap.exists) {
        throw const BookingException('This ride is no longer available.');
      }
      final seats = (rideSnap.data()!['seatsLeft'] as num?)?.toInt() ?? 0;
      if (seats <= 0) {
        throw const BookingException('Sorry, this ride is full.');
      }
      final bookingSnap = await tx.get(bookingRef);
      if (bookingSnap.exists) {
        throw const BookingException('You already booked a seat on this ride.');
      }

      tx.update(rideRef, {'seatsLeft': seats - 1});
      tx.set(bookingRef, {
        'rideId': ride.id,
        'driverId': ride.driverId,
        'passengerId': passenger.uid,
        'passengerName': passenger.name,
        'route': ride.route,
        'time': ride.time,
        if (passengerPhone.isNotEmpty) 'passengerPhone': passengerPhone,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}

class BookingException implements Exception {
  final String message;
  const BookingException(this.message);

  @override
  String toString() => message;
}
