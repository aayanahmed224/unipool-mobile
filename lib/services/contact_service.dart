import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';

/// Phone numbers, kept private.
///
/// Firestore:
///   users/{uid}/private/contact      -> apna number (sirf owner)
///   rides/{rideId}/private/contact   -> driver ka number (driver + jis ne
///                                       us ride par seat book ki)
///   bookings/{id}.passengerPhone     -> rider ka number (driver + rider)
class ContactService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _mine(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('contact');

  static DocumentReference<Map<String, dynamic>> _ride(String rideId) =>
      _db.collection('rides').doc(rideId).collection('private').doc('contact');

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

  static Future<void> saveMyPhone(String uid, String phone) =>
      _mine(uid).set({'phone': phone});

  /// Driver ride post karte waqt apna number ride ke saath (private) rakhe.
  static Future<void> attachToRide(String rideId, String phone) =>
      _ride(rideId).set({'phone': phone});

  /// Booked rider ko driver ka number. Na ho ya ijazat na ho to ''.
  static Future<String> driverPhone(String rideId) async {
    try {
      final doc = await _ride(rideId).get();
      return doc.data()?['phone'] as String? ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Phone ka dialer khol deta hai (call khud user lagata hai).
  static Future<bool> call(String phone) =>
      launchUrl(Uri(scheme: 'tel', path: phone));
}
