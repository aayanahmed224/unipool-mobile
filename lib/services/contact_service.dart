import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

/// Phone numbers aur payment accounts, private.
///
/// Firestore:
///   users/{uid}/private/contact      -> apna number (sirf owner)
///   users/{uid}/private/payout       -> driver ka JazzCash/Easypaisa/bank
///   phones/{+92...}                  -> {uid}: ek number sirf ek account
///   rides/{rideId}/private/contact   -> driver ka number + payout (driver
///                                       + jis ne us ride par seat book ki)
///   bookings/{id}.passengerPhone     -> rider ka number (driver + rider)
class ContactService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _mine(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('contact');

  static DocumentReference<Map<String, dynamic>> _payout(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('payout');

  static DocumentReference<Map<String, dynamic>> _ride(String rideId) =>
      _db.collection('rides').doc(rideId).collection('private').doc('contact');

  static DocumentReference<Map<String, dynamic>> _phoneDoc(String phone) =>
      _db.collection('phones').doc(phone);

  /// "0300 1234567" / "92300..." / "+92 300-1234567" -> "+923001234567".
  /// Pakistan ke bahar ke numbers "+" se shuru hon. Ghalat ho to null.
  static String? normalize(String input) {
    var d = input.replaceAll(RegExp(r'[\s\-()]'), '');
    if (d.isEmpty) return null;
    if (d.startsWith('00')) d = '+${d.substring(2)}';
    if (RegExp(r'^03\d{9}$').hasMatch(d)) return '+92${d.substring(1)}';
    if (RegExp(r'^923\d{9}$').hasMatch(d)) return '+$d';
    if (RegExp(r'^\+923\d{9}$').hasMatch(d)) return d;
    if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(d) && !d.startsWith('+92')) {
      return d;
    }
    return null;
  }

  /// "+923001234567" -> "0300 1234567" (Pakistan), warna jaisa hai.
  static String pretty(String phone) {
    if (RegExp(r'^\+923\d{9}$').hasMatch(phone)) {
      final local = '0${phone.substring(3)}';
      return '${local.substring(0, 4)} ${local.substring(4)}';
    }
    return phone;
  }

  static Future<String> myPhone(String uid) async {
    final doc = await _mine(uid).get();
    return doc.data()?['phone'] as String? ?? '';
  }

  /// Number apne account ke naam karta hai (phones/{number}) aur purana
  /// number chhod deta hai. Kisi aur ka ho to [PhoneTakenException].
  static Future<void> setMyPhone(
    String uid,
    String phone, {
    String oldPhone = '',
  }) async {
    if (phone == oldPhone) return;
    if (phone.isNotEmpty) {
      try {
        await _db.runTransaction((tx) async {
          final snap = await tx.get(_phoneDoc(phone));
          if (snap.exists && snap.data()?['uid'] != uid) {
            throw const PhoneTakenException();
          }
          if (!snap.exists) tx.set(_phoneDoc(phone), {'uid': uid});
        });
      } on FirebaseException catch (e) {
        // Kisi aur ka number parhne ki ijazat nahi = number le liya gaya hai
        if (e.code == 'permission-denied') throw const PhoneTakenException();
        rethrow;
      }
    }
    await _mine(uid).set({'phone': phone});
    if (oldPhone.isNotEmpty) {
      await _phoneDoc(oldPhone).delete().catchError((_) {});
    }
  }

  /// Driver ka payment account: {method, number, title}
  static Future<Map<String, String>> myPayout(String uid) async {
    final d = (await _payout(uid).get()).data() ?? {};
    return d.map((k, v) => MapEntry(k, '$v'));
  }

  static Future<void> saveMyPayout(String uid, Map<String, String> payout) =>
      _payout(uid).set(payout);

  /// Driver ride post karte waqt apna number aur payment account ride ke
  /// saath (private) rakhe.
  static Future<void> attachToRide(
    String rideId,
    String phone, {
    Map<String, String> payout = const {},
  }) =>
      _ride(rideId)
          .set({'phone': phone, if (payout.isNotEmpty) 'payout': payout});

  static Future<Map<String, dynamic>> _rideContact(String rideId) async {
    try {
      return (await _ride(rideId).get()).data() ?? {};
    } catch (_) {
      return {};
    }
  }

  /// Booked rider ko driver ka number. Na ho ya ijazat na ho to ''.
  static Future<String> driverPhone(String rideId) async =>
      (await _rideContact(rideId))['phone'] as String? ?? '';

  /// Booked rider ko driver ka payment account ({} = sirf cash)
  static Future<Map<String, String>> driverPayout(String rideId) async {
    final p = (await _rideContact(rideId))['payout'];
    if (p is! Map) return {};
    return p.map((k, v) => MapEntry('$k', '$v'));
  }

  /// Phone ka dialer khol deta hai (call khud user lagata hai).
  static Future<bool> call(String phone) =>
      launchUrl(Uri(scheme: 'tel', path: phone));
}

class PhoneTakenException implements Exception {
  const PhoneTakenException();

  @override
  String toString() =>
      'This mobile number is already used by another UniPool account.';
}
