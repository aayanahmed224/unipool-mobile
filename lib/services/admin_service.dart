import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../user_data.dart';
import 'auth_service.dart';
import 'contact_service.dart';
import 'push_service.dart';

/// App ki taraf se woh data jo baad mein web ka ADMIN PANEL dekhega /
/// sambhalega (docs/ADMIN_PANEL.md dekhein).
///
///   verifications/{uid}  ID verify karwane ki request (CNIC, licence, card)
///   reports/{id}         kisi user ki shikayat
///   config/app           admin ka announcement (sab ko banner)
///   admins/{uid}         kaun admin hai (sirf console / admin panel se)
///   users/{uid}.status   'active' / 'suspended' (admin rokta hai)
///   users/{uid}.idVerified  admin ne pehchaan pakki ki

// ======================================================================
// ID verification
// ======================================================================

class Verification {
  final String status; // 'none' / 'pending' / 'approved' / 'rejected'
  final String note; // admin ki wajah (reject par)
  final DateTime? submittedAt;

  const Verification({this.status = 'none', this.note = '', this.submittedAt});

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}

class VerificationService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('verifications').doc(uid);

  static Stream<Verification> watch(String uid) =>
      _doc(uid).snapshots().map((d) {
        final m = d.data();
        if (m == null) return const Verification();
        return Verification(
          status: m['status'] as String? ?? 'pending',
          note: m['note'] as String? ?? '',
          submittedAt: (m['submittedAt'] as Timestamp?)?.toDate(),
        );
      });

  /// [images]: 'cnicFront', 'cnicBack', 'licence', 'studentCard' ->
  /// chhoti JPEG base64. Admin panel inhe dekh kar approve / reject karega.
  static Future<void> submit(
    AppUser user,
    Map<String, String> images, {
    String cnicNumber = '',
  }) => _doc(user.uid).set({
    'uid': user.uid,
    'name': user.name,
    'email': user.email,
    'isDriver': user.isDriver,
    'vehicle': user.vehicle,
    'cnicNumber': cnicNumber,
    ...images,
    'status': 'pending',
    'note': '',
    'submittedAt': FieldValue.serverTimestamp(),
  });
}

// ======================================================================
// Reports + block
// ======================================================================

class ReportService {
  static final _db = FirebaseFirestore.instance;

  static const reasons = [
    'Unsafe driving',
    'Rude or abusive behaviour',
    'Did not show up',
    'Asked for more money',
    'Fake profile',
    'Harassment',
    'Other',
  ];

  static Future<void> report({
    required AppUser from,
    required String againstUid,
    required String againstName,
    required String reason,
    String details = '',
    String bookingId = '',
  }) => _db.collection('reports').add({
    'from': from.uid,
    'fromName': from.name,
    'against': againstUid,
    'againstName': againstName,
    'reason': reason,
    'details': details.trim(),
    'bookingId': bookingId,
    'status': 'open', // admin: 'open' / 'reviewing' / 'closed'
    'createdAt': FieldValue.serverTimestamp(),
  });
}

/// Block kiye hue log: un ki rides nazar nahi aatin.
///   users/{uid}/private/blocked  {uids: [...]}
class BlockService {
  static final _db = FirebaseFirestore.instance;
  static final blocked = <String>{};
  static StreamSubscription? _sub;

  static DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('blocked');

  static void start(String uid) {
    _sub?.cancel();
    _sub = _doc(uid).snapshots().listen((d) {
      blocked
        ..clear()
        ..addAll(List<String>.from(d.data()?['uids'] as List? ?? const []));
    }, onError: (_) {});
  }

  static void stop() {
    _sub?.cancel();
    blocked.clear();
  }

  static Future<void> block(String me, String other) async {
    blocked.add(other);
    await _doc(me).set({
      'uids': FieldValue.arrayUnion([other]),
    }, SetOptions(merge: true));
  }

  static Future<void> unblock(String me, String other) async {
    blocked.remove(other);
    await _doc(me).set({
      'uids': FieldValue.arrayRemove([other]),
    }, SetOptions(merge: true));
  }
}

// ======================================================================
// Announcements (admin -> sab)
// ======================================================================

class Announcement {
  final String text;
  final String level; // 'info' / 'warning'
  const Announcement(this.text, this.level);
}

class AppConfigService {
  static Stream<Announcement?> watchAnnouncement() => FirebaseFirestore.instance
      .collection('config')
      .doc('app')
      .snapshots()
      .map((d) {
        final t = (d.data()?['announcement'] as String? ?? '').trim();
        if (t.isEmpty) return null;
        return Announcement(
          t,
          d.data()?['announcementLevel'] as String? ?? 'info',
        );
      })
      .handleError((_) {});
}

// ======================================================================
// Account delete (Play Store ki shart)
// ======================================================================

class AccountService {
  /// Account mitata hai: aane wali rides cancel, number, private data aur
  /// photo hata kar profile "Deleted user" bana deta hai (doosron ki history
  /// ke liye), phir login account delete. Pehle [AuthService.confirmIdentity].
  static Future<void> deleteAccount(AppUser user) async {
    final db = FirebaseFirestore.instance;
    final uid = user.uid;

    // Meri aane wali rides cancel (riders ko khabar)
    final rides = await db
        .collection('rides')
        .where('driverId', isEqualTo: uid)
        .get();
    for (final d in rides.docs) {
      final r = RidePool.fromDoc(d);
      if (r.isActive) {
        await d.reference.update({
          'status': 'cancelled',
          'cancelReason': 'Driver deleted their account',
        });
        unawaited(PushService.notify('cancel', {'rideId': r.id}));
      }
    }

    await PushService.stop(uid);
    final phone = await ContactService.myPhone(uid).catchError((_) => '');
    if (phone.isNotEmpty) {
      await db.collection('phones').doc(phone).delete().catchError((_) {});
    }
    for (final p in ['contact', 'payout', 'push', 'blocked']) {
      await db
          .collection('users')
          .doc(uid)
          .collection('private')
          .doc(p)
          .delete()
          .catchError((_) {});
    }
    await db.collection('verifications').doc(uid).delete().catchError((_) {});
    for (final t in ['bike', 'car']) {
      await db
          .collection('vehicles')
          .doc('${uid}_$t')
          .delete()
          .catchError((_) {});
    }
    // update (set nahi): admin wale fields (status, idVerified) user nahi chhoo sakta
    await db.collection('users').doc(uid).update({
      'name': 'Deleted user',
      'email': '',
      'isDriver': false,
      'vehicle': '',
      'photo': '',
      'university': '',
      'gender': '',
      'isVerified': false,
      'deleted': true,
    });
    await FirebaseAuth.instance.currentUser?.delete();
    await AuthService.signOut().catchError((_) {});
  }
}

// ======================================================================
// Suspended account: review request (appeal)
// ======================================================================

/// appeals/{uid}: suspend hua user sirf yeh bhej sakta hai.
///   {uid, name, email, message, status: pending | accepted | rejected,
///    note (admin ki wajah), createdAt}
/// Admin "Accept" kare to users/{uid}.status = 'active' (account khul jata
/// hai); "Reject" par account band hi rehta hai.
class Appeal {
  final String status; // 'none' / 'pending' / 'accepted' / 'rejected'
  final String message;
  final String note;
  final DateTime? createdAt;

  const Appeal({
    this.status = 'none',
    this.message = '',
    this.note = '',
    this.createdAt,
  });

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';
}

class AppealService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      _db.collection('appeals').doc(uid);

  static Stream<Appeal> watch(String uid) => _doc(uid).snapshots().map((d) {
    final m = d.data();
    if (m == null) return const Appeal();
    return Appeal(
      status: m['status'] as String? ?? 'pending',
      message: m['message'] as String? ?? '',
      note: m['note'] as String? ?? '',
      createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
    );
  });

  static Future<void> submit(AppUser user, String message) =>
      _doc(user.uid).set({
        'uid': user.uid,
        'name': user.name,
        'email': user.email,
        'message': message.trim(),
        'status': 'pending',
        'note': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
}
