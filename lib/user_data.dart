import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'data/locations.dart';

/// University email (Pakistan: *.edu.pk). Aisi email verify ho jaye to
/// green "Verified" badge milta hai. Kisi bhi university ke liye.
bool isUniversityEmail(String email) {
  final e = email.trim().toLowerCase();
  return e.endsWith('.edu.pk') || e.endsWith('.edu');
}

/// Firestore collection: users/{uid}
class AppUser {
  final String uid;
  final String name;
  final String email;
  final bool isDriver;
  final String vehicle; // Sirf driver ke liye (e.g. Honda CG 125)
  final bool isVerified;
  final String photo; // Profile photo: chhoti JPEG, base64 mein ('' = koi nahi)
  final String university; // Optional ('' = nahi chuni)

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.isDriver,
    this.vehicle = '',
    this.isVerified = false,
    this.photo = '',
    this.university = '',
  });

  /// Purane UI ke liye label, e.g. "Driver • Honda CG 125"
  String get roleLabel => isDriver ? 'Driver, $vehicle' : 'Rider';

  Map<String, dynamic> toMap() => {
    'name': name,
    'email': email,
    'isDriver': isDriver,
    'vehicle': vehicle,
    'isVerified': isVerified,
    'university': university,
  };

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) => AppUser(
    uid: uid,
    name: data['name'] as String? ?? '',
    email: data['email'] as String? ?? '',
    isDriver: data['isDriver'] as bool? ?? false,
    vehicle: data['vehicle'] as String? ?? '',
    isVerified: data['isVerified'] as bool? ?? false,
    photo: data['photo'] as String? ?? '',
    university: data['university'] as String? ?? '',
  );

  AppUser copyWith({bool? isVerified, String? photo, String? university}) =>
      AppUser(
        uid: uid,
        name: name,
        email: email,
        isDriver: isDriver,
        vehicle: vehicle,
        isVerified: isVerified ?? this.isVerified,
        photo: photo ?? this.photo,
        university: university ?? this.university,
      );
}

/// Firestore collection: rides/{rideId}
class RidePool {
  final String id;
  final String driverId;
  final String driverName;
  final String from;
  final String to;
  final String route; // "<from> to <to>" (purane rides ke liye bhi)
  final String time;
  final String vehicle;
  final int seatsLeft;
  final int pricePerSeat;

  /// Map se chuni gayi exact jagahen (purane rides mein null hoti hain)
  final LatLng? fromPoint;
  final LatLng? toPoint;

  /// Map par dikhane ke liye: exact point, warna naam se andaza
  LatLng? get start => fromPoint ?? coordsFor(from);
  LatLng? get end => toPoint ?? coordsFor(to);

  RidePool({
    this.id = '',
    required this.driverId,
    required this.driverName,
    required this.from,
    required this.to,
    required this.time,
    required this.vehicle,
    required this.seatsLeft,
    required this.pricePerSeat,
    this.fromPoint,
    this.toPoint,
    String? route,
  }) : route = route ?? '$from to $to';

  Map<String, dynamic> toMap() => {
    'driverId': driverId,
    'driverName': driverName,
    'from': from,
    'to': to,
    'route': route,
    'time': time,
    'vehicle': vehicle,
    'seatsLeft': seatsLeft,
    'pricePerSeat': pricePerSeat,
    if (fromPoint != null)
      'fromGeo': GeoPoint(fromPoint!.latitude, fromPoint!.longitude),
    if (toPoint != null)
      'toGeo': GeoPoint(toPoint!.latitude, toPoint!.longitude),
    'createdAt': FieldValue.serverTimestamp(),
  };

  factory RidePool.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    final route = data['route'] as String? ?? '';
    // Purane rides mein sirf "route" tha: "NewCity to COMSATS Wah"
    final parts = route.split(' to ');
    return RidePool(
      id: doc.id,
      driverId: data['driverId'] as String? ?? '',
      driverName: data['driverName'] as String? ?? '',
      from: data['from'] as String? ?? parts.first,
      to: data['to'] as String? ?? (parts.length > 1 ? parts.last : ''),
      route: route,
      time: data['time'] as String? ?? '',
      vehicle: data['vehicle'] as String? ?? '',
      seatsLeft: (data['seatsLeft'] as num?)?.toInt() ?? 0,
      pricePerSeat: (data['pricePerSeat'] as num?)?.toInt() ?? 0,
      fromPoint: _toLatLng(data['fromGeo']),
      toPoint: _toLatLng(data['toGeo']),
    );
  }

  static LatLng? _toLatLng(Object? v) =>
      v is GeoPoint ? LatLng(v.latitude, v.longitude) : null;
}

/// Firestore collection: bookings/{rideId}_{passengerUid}
class Booking {
  final String id;
  final String rideId;
  final String driverId;
  final String passengerId;
  final String passengerName;
  final String passengerPhone; // '' agar rider ne number nahi diya
  final String route;
  final String time;
  final DateTime? createdAt;

  Booking({
    required this.id,
    required this.rideId,
    required this.driverId,
    required this.passengerId,
    required this.passengerName,
    this.passengerPhone = '',
    required this.route,
    required this.time,
    this.createdAt,
  });

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return Booking(
      id: doc.id,
      rideId: data['rideId'] as String? ?? '',
      driverId: data['driverId'] as String? ?? '',
      passengerId: data['passengerId'] as String? ?? '',
      passengerName: data['passengerName'] as String? ?? '',
      passengerPhone: data['passengerPhone'] as String? ?? '',
      route: data['route'] as String? ?? '',
      time: data['time'] as String? ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
