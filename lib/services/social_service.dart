import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import '../user_data.dart';
import 'push_service.dart';

/// Chat (rider <-> driver, har booking ki apni chat).
///   bookings/{bookingId}/messages/{id}  {from, text, at}
class ChatService {
  static final _db = FirebaseFirestore.instance;

  /// Abhi kaun si chat khuli hai (us chat ki notification na dikhao)
  static String? openBookingId;

  static CollectionReference<Map<String, dynamic>> _msgs(String bookingId) =>
      _db.collection('bookings').doc(bookingId).collection('messages');

  /// includeMetadataChanges: message server tak pahunchte hi 🕓 se ✓
  static Stream<List<ChatMessage>> watch(String bookingId) =>
      _msgs(bookingId)
          .orderBy('at')
          .limitToLast(200)
          .snapshots(includeMetadataChanges: true)
          .map(
            (s) => s.docs
                .map(
                  (d) => d.metadata.hasPendingWrites
                      ? ChatMessage(
                          id: d.id,
                          from: d.data()['from'] as String? ?? '',
                          text: d.data()['text'] as String? ?? '',
                        )
                      : ChatMessage.fromDoc(d),
                )
                .toList(),
          );

  /// Kitne messages maine abhi nahi parhe (Chat button par badge)
  static Stream<int> unreadCount(String bookingId, String me) =>
      _msgs(bookingId)
          .where('read', isEqualTo: false)
          .snapshots()
          .map((s) => s.docs.where((d) => d.data()['from'] != me).length)
          .handleError((_) {});

  /// Doosre ke jo messages maine dekh liye, unhe "read" (✓✓)
  static Future<void> markRead(
    String bookingId,
    String me,
    List<ChatMessage> msgs,
  ) async {
    final unread = msgs.where((m) => m.from != me && !m.read && m.at != null);
    if (unread.isEmpty) return;
    final batch = _db.batch();
    for (final m in unread) {
      batch.update(_msgs(bookingId).doc(m.id), {'read': true});
    }
    await batch.commit().catchError((_) {});
  }

  static Future<void> send(String bookingId, String from, String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    final ref = await _msgs(bookingId).add({
      'from': from,
      'text': t.length > 1000 ? t.substring(0, 1000) : t,
      'at': FieldValue.serverTimestamp(),
      'read': false,
    });
    unawaited(
      PushService.notify('chat', {'bookingId': bookingId, 'messageId': ref.id}),
    );
  }
}

/// Reviews: ride ke baad rider driver ko, driver rider ko stars deta hai.
///   reviews/{bookingId}_{fromUid}  {bookingId, from, fromName, to, stars,
///                                   comment, createdAt}
class ReviewService {
  static final _db = FirebaseFirestore.instance;
  static final Map<String, Future<(double, int)>> _cache = {};

  static CollectionReference<Map<String, dynamic>> get _reviews =>
      _db.collection('reviews');

  static Future<void> submit({
    required Booking booking,
    required AppUser from,
    required String toUid,
    required int stars,
    String comment = '',
  }) async {
    await _reviews.doc('${booking.id}_${from.uid}').set({
      'bookingId': booking.id,
      'from': from.uid,
      'fromName': from.name,
      'to': toUid,
      'stars': stars,
      'comment': comment.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    _cache.remove(toUid);
  }

  /// Is booking par maine review de diya?
  static Future<bool> done(String bookingId, String fromUid) async {
    try {
      return (await _reviews.doc('${bookingId}_$fromUid').get()).exists;
    } catch (_) {
      return false;
    }
  }

  /// (average, count). Ek dafa laa kar yaad rakhta hai.
  static Future<(double, int)> ratingOf(String uid) =>
      _cache.putIfAbsent(uid, () async {
        try {
          final snap = await _reviews.where('to', isEqualTo: uid).get();
          if (snap.docs.isEmpty) return (0.0, 0);
          final total = snap.docs.fold<int>(
            0,
            (s, d) => s + ((d.data()['stars'] as num?)?.toInt() ?? 0),
          );
          return (total / snap.docs.length, snap.docs.length);
        } catch (_) {
          _cache.remove(uid);
          return (0.0, 0);
        }
      });

  static Future<List<Review>> reviewsOf(String uid) async {
    final snap = await _reviews.where('to', isEqualTo: uid).get();
    final list = snap.docs.map((d) => Review.fromMap(d.data())).toList();
    list.sort(
      (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
        a.createdAt ?? DateTime(2000),
      ),
    );
    return list;
  }
}

/// Live location (inDrive jaisa): pickup ke waqt rider aur driver ek
/// doosre ko map par dekh sakte hain. Sirf jab screen khuli ho.
///   bookings/{bookingId}/live/{uid}  {lat, lng, at}
class LiveService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _doc(
    String bookingId,
    String uid,
  ) => _db.collection('bookings').doc(bookingId).collection('live').doc(uid);

  static Future<void> share(String bookingId, String uid, LatLng p) =>
      _doc(bookingId, uid).set({
        'lat': p.latitude,
        'lng': p.longitude,
        'at': FieldValue.serverTimestamp(),
      });

  static Future<void> stop(String bookingId, String uid) =>
      _doc(bookingId, uid).delete().catchError((_) {});

  /// Doosre ki location (null = share nahi ho rahi)
  static Stream<(LatLng, DateTime?)?> watch(String bookingId, String uid) =>
      _doc(bookingId, uid).snapshots().map((d) {
        final m = d.data();
        if (m == null) return null;
        return (
          LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
          (m['at'] as Timestamp?)?.toDate(),
        );
      });
}
