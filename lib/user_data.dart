import 'package:cloud_firestore/cloud_firestore.dart';

/// Official COMSATS Wah email domain. Isi domain wale (verified) emails ko
/// green "Verified Campus Member" badge milta hai.
const String campusEmailDomain = '@cuwah.edu.pk';

bool isCampusEmail(String email) =>
    email.trim().toLowerCase().endsWith(campusEmailDomain);

/// Firestore collection: users/{uid}
class AppUser {
  final String uid;
  final String name;
  final String email;
  final bool isDriver;
  final String vehicle; // Sirf driver ke liye (e.g. Honda CG 125)
  final bool isVerified;

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.isDriver,
    this.vehicle = '',
    this.isVerified = false,
  });

  /// Purane UI ke liye label, e.g. "Driver • Honda CG 125"
  String get roleLabel =>
      isDriver ? 'Driver • $vehicle' : 'Passenger • Student';

  Map<String, dynamic> toMap() => {
    'name': name,
    'email': email,
    'isDriver': isDriver,
    'vehicle': vehicle,
    'isVerified': isVerified,
  };

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) => AppUser(
    uid: uid,
    name: data['name'] as String? ?? '',
    email: data['email'] as String? ?? '',
    isDriver: data['isDriver'] as bool? ?? false,
    vehicle: data['vehicle'] as String? ?? '',
    isVerified: data['isVerified'] as bool? ?? false,
  );

  AppUser copyWith({bool? isVerified}) => AppUser(
    uid: uid,
    name: name,
    email: email,
    isDriver: isDriver,
    vehicle: vehicle,
    isVerified: isVerified ?? this.isVerified,
  );
}

/// Firestore collection: rides/{rideId}
class RidePool {
  final String id;
  final String driverId;
  final String driverName;
  final String route;
  final String time;
  final String vehicle;
  final int seatsLeft;
  final int pricePerSeat;

  RidePool({
    this.id = '',
    required this.driverId,
    required this.driverName,
    required this.route,
    required this.time,
    required this.vehicle,
    required this.seatsLeft,
    required this.pricePerSeat,
  });

  Map<String, dynamic> toMap() => {
    'driverId': driverId,
    'driverName': driverName,
    'route': route,
    'time': time,
    'vehicle': vehicle,
    'seatsLeft': seatsLeft,
    'pricePerSeat': pricePerSeat,
    'createdAt': FieldValue.serverTimestamp(),
  };

  factory RidePool.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return RidePool(
      id: doc.id,
      driverId: data['driverId'] as String? ?? '',
      driverName: data['driverName'] as String? ?? '',
      route: data['route'] as String? ?? '',
      time: data['time'] as String? ?? '',
      vehicle: data['vehicle'] as String? ?? '',
      seatsLeft: (data['seatsLeft'] as num?)?.toInt() ?? 0,
      pricePerSeat: (data['pricePerSeat'] as num?)?.toInt() ?? 0,
    );
  }
}
