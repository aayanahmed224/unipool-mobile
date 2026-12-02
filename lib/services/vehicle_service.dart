import 'package:cloud_firestore/cloud_firestore.dart';

/// Ek gaari / bike jo driver ne tasdeeq ke liye bheji.
///   vehicles/{uid}_{bike|car}
///     {uid, ownerName, type, model, plate, cardPhoto (base64 JPEG),
///      status: pending | approved | rejected, note, submittedAt}
/// Ride sirf "approved" gaari se post ho sakti hai (Firestore rules bhi
/// yahi check karte hain). Admin panel Approve / Reject karta hai.
class Vehicle {
  final String uid;
  final String type; // 'bike' / 'car'
  final String model;
  final String plate;
  final String status;
  final String note;
  final DateTime? submittedAt;

  const Vehicle({
    required this.uid,
    required this.type,
    required this.model,
    required this.plate,
    required this.status,
    this.note = '',
    this.submittedAt,
  });

  bool get isApproved => status == 'approved';
  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  /// "Honda CG 125 · LEA-1234"
  String get label => plate.isEmpty ? model : '$model · $plate';

  factory Vehicle.fromMap(Map<String, dynamic> d) => Vehicle(
    uid: d['uid'] as String? ?? '',
    type: d['type'] as String? ?? 'car',
    model: d['model'] as String? ?? '',
    plate: d['plate'] as String? ?? '',
    status: d['status'] as String? ?? 'pending',
    note: d['note'] as String? ?? '',
    submittedAt: (d['submittedAt'] as Timestamp?)?.toDate(),
  );
}

class VehicleService {
  static final _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _doc(
    String uid,
    String type,
  ) => _db.collection('vehicles').doc('${uid}_$type');

  /// Driver ki dono gaariyan: {'bike': ..., 'car': ...} (jo bheji hon)
  static Stream<Map<String, Vehicle>> watchMine(String uid) => _db
      .collection('vehicles')
      .where('uid', isEqualTo: uid)
      .snapshots()
      .map(
        (s) => {
          for (final d in s.docs)
            (d.data()['type'] as String? ?? 'car'): Vehicle.fromMap(d.data()),
        },
      );

  /// "lea 1234" / "LEA-1234" / "ABC123" -> "LEA-1234" / "ABC-123".
  /// Ghalat ho to null.
  static String? normalizePlate(String input) {
    final s = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final m = RegExp(r'^([A-Z]{1,4})(\d{1,4})$').firstMatch(s);
    if (m == null) return null;
    return '${m.group(1)}-${m.group(2)}';
  }

  /// Naya / badla hua vehicle bhejo: status hamesha 'pending' (admin
  /// approve karega).
  static Future<void> submit({
    required String uid,
    required String ownerName,
    required String type,
    required String model,
    required String plate,
    required String cardPhoto,
  }) => _doc(uid, type).set({
    'uid': uid,
    'ownerName': ownerName,
    'type': type,
    'model': model.trim(),
    'plate': plate,
    'cardPhoto': cardPhoto,
    'status': 'pending',
    'note': '',
    'submittedAt': FieldValue.serverTimestamp(),
  });

  static Future<void> remove(String uid, String type) =>
      _doc(uid, type).delete();
}
