import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:latlong2/latlong.dart';

import 'data/locations.dart';

/// University email (Pakistan: *.edu.pk). Aisi email verify ho jaye to
/// green "Verified" badge milta hai. Kisi bhi university ke liye.
bool isUniversityEmail(String email) {
  final e = email.trim().toLowerCase();
  return e.endsWith('.edu.pk') || e.endsWith('.edu');
}

/// 'bike' ya 'car'. Purane data mein sirf naam tha: naam se andaza.
String vehicleTypeOf(String name) {
  final n = name.toLowerCase();
  const bikeWords = [
    'bike',
    'motorbike',
    'motorcycle',
    'cg',
    'cd 70',
    'cd70',
    '125',
    '70cc',
    'yamaha',
    'ybr',
    'suzuki gs',
    'gs 150',
    'gd 110',
    'road prince',
    'united',
    'unique',
    'super power',
    'scooter',
    'vespa',
  ];
  return bikeWords.any(n.contains) ? 'bike' : 'car';
}

/// Firestore collection: users/{uid}
class AppUser {
  final String uid;
  final String name;
  final String email;
  final bool isDriver;
  final String vehicle; // Aakhri istemal hui gaari (purana field)
  final String bike; // e.g. Honda CG 125 ('' = nahi)
  final String car; // e.g. Suzuki Cultus ('' = nahi)
  final bool isVerified;
  final String photo; // Profile photo: chhoti JPEG, base64 mein ('' = koi nahi)
  final String university; // Optional ('' = nahi chuni)
  final String gender; // 'female' / 'male' / '' (women-only rides ke liye)

  /// Admin ne CNIC / licence dekh kar pehchaan pakki ki (admin panel se)
  final bool idVerified;

  /// 'active' / 'suspended' (admin ne roka) / 'deleted'
  final String status;
  final String statusNote; // admin ki wajah

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.isDriver,
    this.vehicle = '',
    this.bike = '',
    this.car = '',
    this.isVerified = false,
    this.photo = '',
    this.university = '',
    this.gender = '',
    this.idVerified = false,
    this.status = 'active',
    this.statusNote = '',
  });

  bool get isSuspended => status == 'suspended';

  /// Bike / car, purane 'vehicle' field ko bhi samjhe
  String get myBike => bike.isNotEmpty
      ? bike
      : (vehicleTypeOf(vehicle) == 'bike' ? vehicle : '');
  String get myCar => car.isNotEmpty
      ? car
      : (vehicle.isNotEmpty && vehicleTypeOf(vehicle) == 'car' ? vehicle : '');
  bool get hasVehicle => myBike.isNotEmpty || myCar.isNotEmpty;

  String get firstName => name.trim().split(' ').first;

  /// Purane UI ke liye label, e.g. "Driver • Honda CG 125"
  String get roleLabel => isDriver ? 'Driver, $vehicle' : 'Rider';

  Map<String, dynamic> toMap() => {
    'name': name,
    'email': email,
    'isDriver': isDriver,
    'vehicle': vehicle,
    'bike': bike,
    'car': car,
    'isVerified': isVerified,
    'university': university,
    'gender': gender,
  };

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) => AppUser(
    uid: uid,
    name: data['name'] as String? ?? '',
    email: data['email'] as String? ?? '',
    isDriver: data['isDriver'] as bool? ?? false,
    vehicle: data['vehicle'] as String? ?? '',
    bike: data['bike'] as String? ?? '',
    car: data['car'] as String? ?? '',
    isVerified: data['isVerified'] as bool? ?? false,
    photo: data['photo'] as String? ?? '',
    university: data['university'] as String? ?? '',
    gender: data['gender'] as String? ?? '',
    idVerified: data['idVerified'] as bool? ?? false,
    status: data['status'] as String? ?? 'active',
    statusNote: data['statusNote'] as String? ?? '',
  );

  AppUser copyWith({
    bool? isVerified,
    String? photo,
    String? university,
    String? gender,
    bool? isDriver,
    String? vehicle,
    String? bike,
    String? car,
  }) => AppUser(
    uid: uid,
    name: name,
    email: email,
    isDriver: isDriver ?? this.isDriver,
    vehicle: vehicle ?? this.vehicle,
    bike: bike ?? this.bike,
    car: car ?? this.car,
    isVerified: isVerified ?? this.isVerified,
    photo: photo ?? this.photo,
    university: university ?? this.university,
    gender: gender ?? this.gender,
    idVerified: idVerified,
    status: status,
    statusNote: statusNote,
  );
}

/// Ride ki pasand (driver chunta hai), ride card par chips.
class RidePrefs {
  static const womenOnly = 'women';
  static const ac = 'ac';
  static const noSmoking = 'nosmoke';
  static const luggage = 'luggage';
  static const quiet = 'quiet';

  static const all = [womenOnly, ac, noSmoking, luggage, quiet];

  static String label(String p) => switch (p) {
    womenOnly => 'Women only',
    ac => 'AC',
    noSmoking => 'No smoking',
    luggage => 'Luggage OK',
    quiet => 'Quiet ride',
    _ => p,
  };
}

/// Ride kitni der baad "purani" ho kar list se hat jati hai
const rideGrace = Duration(minutes: 15);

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
  final String vehicleType; // 'bike' / 'car'
  final String vehiclePlate; // tasdeeq shuda number plate ('' purani rides)
  final int seatsLeft;
  final int seatsTotal;
  final int pricePerSeat;
  final DateTime? departAt; // Pura waqt (date + time). Purane rides: null
  final DateTime? createdAt;
  final String status; // 'open' / 'cancelled'
  final String cancelReason;
  final List<String> prefs;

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
    String? vehicleType,
    this.vehiclePlate = '',
    required this.seatsLeft,
    int? seatsTotal,
    required this.pricePerSeat,
    this.departAt,
    this.createdAt,
    this.status = 'open',
    this.cancelReason = '',
    this.prefs = const [],
    this.fromPoint,
    this.toPoint,
    String? route,
  }) : route = route ?? '$from to $to',
       vehicleType = vehicleType ?? vehicleTypeOf(vehicle),
       seatsTotal = seatsTotal ?? seatsLeft;

  bool get isCancelled => status == 'cancelled';
  bool get womenOnly => prefs.contains(RidePrefs.womenOnly);

  /// Ride ka waqt. Purane rides (bina date): post hone ka din
  DateTime get when =>
      departAt ?? (createdAt ?? DateTime.now()).add(const Duration(hours: 12));

  /// Waqt guzar gaya (15 min ki gunjaish ke baad): list se hat jati hai
  bool get isPast => DateTime.now().isAfter(when.add(rideGrace));

  /// Book ho sakti hai / list mein dikhni chahiye
  bool get isActive => !isCancelled && !isPast;

  /// "Today", "Tomorrow", "Mon 24 Nov"
  String get dayLabel => departAt == null ? '' : dayText(departAt!);

  Map<String, dynamic> toMap() => {
    'driverId': driverId,
    'driverName': driverName,
    'from': from,
    'to': to,
    'route': route,
    'time': time,
    'vehicle': vehicle,
    'vehicleType': vehicleType,
    if (vehiclePlate.isNotEmpty) 'vehiclePlate': vehiclePlate,
    'seatsLeft': seatsLeft,
    'seatsTotal': seatsTotal,
    'pricePerSeat': pricePerSeat,
    if (departAt != null) 'departAt': Timestamp.fromDate(departAt!),
    'status': status,
    'prefs': prefs,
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
    final seatsLeft = (data['seatsLeft'] as num?)?.toInt() ?? 0;
    return RidePool(
      id: doc.id,
      driverId: data['driverId'] as String? ?? '',
      driverName: data['driverName'] as String? ?? '',
      from: data['from'] as String? ?? parts.first,
      to: data['to'] as String? ?? (parts.length > 1 ? parts.last : ''),
      route: route,
      time: data['time'] as String? ?? '',
      vehicle: data['vehicle'] as String? ?? '',
      vehicleType: data['vehicleType'] as String?,
      vehiclePlate: data['vehiclePlate'] as String? ?? '',
      seatsLeft: seatsLeft,
      seatsTotal: (data['seatsTotal'] as num?)?.toInt() ?? seatsLeft,
      pricePerSeat: (data['pricePerSeat'] as num?)?.toInt() ?? 0,
      departAt: (data['departAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      status: data['status'] as String? ?? 'open',
      cancelReason: data['cancelReason'] as String? ?? '',
      prefs: List<String>.from(data['prefs'] as List? ?? const []),
      fromPoint: _toLatLng(data['fromGeo']),
      toPoint: _toLatLng(data['toGeo']),
    );
  }

  static LatLng? _toLatLng(Object? v) =>
      v is GeoPoint ? LatLng(v.latitude, v.longitude) : null;
}

/// Payment ke tareeqe (asli paisa app se nahi guzarta: rider driver ko
/// cash ya apne wallet se bhejta hai, driver "received" confirm karta hai)
class PayMethod {
  static const cash = 'cash';
  static const jazzcash = 'jazzcash';
  static const easypaisa = 'easypaisa';
  static const bank = 'bank';

  static const all = [cash, jazzcash, easypaisa, bank];

  static String label(String m) => switch (m) {
    cash => 'Cash',
    jazzcash => 'JazzCash',
    easypaisa => 'Easypaisa',
    bank => 'Bank transfer',
    _ => 'Cash',
  };
}

/// Firestore collection: bookings/{rideId}_{passengerUid}
class Booking {
  final String id;
  final String rideId;
  final String driverId;
  final String driverName;
  final String passengerId;
  final String passengerName;
  final String passengerPhone; // '' agar rider ne number nahi diya
  final String route;
  final String time;
  final DateTime? departAt;
  final int price;
  final DateTime? createdAt;

  final String status; // 'booked' / 'cancelled'
  final String cancelledBy; // 'rider' / 'driver'
  final String cancelReason;

  final String payMethod; // PayMethod
  /// 'unpaid' / 'sent' (rider) / 'paid' (driver ne mana) /
  /// 'refunded' (ride cancel hui, driver ne paise wapas kiye)
  final String payStatus;
  final DateTime? paidAt;
  final DateTime? refundedAt;

  /// Driver pickup par pohanch gaya (inDrive jaisa "I'm here")
  final DateTime? arrivedAt;

  Booking({
    required this.id,
    required this.rideId,
    required this.driverId,
    this.driverName = '',
    required this.passengerId,
    required this.passengerName,
    this.passengerPhone = '',
    required this.route,
    required this.time,
    this.departAt,
    this.price = 0,
    this.createdAt,
    this.status = 'booked',
    this.cancelledBy = '',
    this.cancelReason = '',
    this.payMethod = PayMethod.cash,
    this.payStatus = 'unpaid',
    this.paidAt,
    this.refundedAt,
    this.arrivedAt,
  });

  bool get driverArrived => arrivedAt != null;

  bool get isCancelled => status == 'cancelled';
  bool get isPaid => payStatus == 'paid';
  bool get isRefunded => payStatus == 'refunded';

  /// Refund slip number, e.g. RF-7F3A21
  String get refundNo => receiptNo.replaceFirst('UP-', 'RF-');

  /// Purani bookings mein driver ka naam / kiraya / date nahi thi: ride se lo
  Booking fillFrom(RidePool? r) {
    if (r == null || (driverName.isNotEmpty && price > 0 && departAt != null)) {
      return this;
    }
    return Booking(
      id: id,
      rideId: rideId,
      driverId: driverId,
      driverName: driverName.isEmpty ? r.driverName : driverName,
      passengerId: passengerId,
      passengerName: passengerName,
      passengerPhone: passengerPhone,
      route: route.isEmpty ? r.route : route,
      time: time.isEmpty ? r.time : time,
      departAt: departAt ?? r.departAt,
      price: price > 0 ? price : r.pricePerSeat,
      createdAt: createdAt,
      status: status,
      cancelledBy: cancelledBy,
      cancelReason: cancelReason,
      payMethod: payMethod,
      payStatus: payStatus,
      paidAt: paidAt,
      refundedAt: refundedAt,
      arrivedAt: arrivedAt,
    );
  }

  /// Receipt number, e.g. UP-7F3A21
  String get receiptNo {
    final s = id.replaceAll('_', '').toUpperCase();
    return 'UP-${s.length > 6 ? s.substring(0, 6) : s}';
  }

  /// Ride ka waqt guzar chuka (history / review)
  bool get isPast =>
      departAt != null && DateTime.now().isAfter(departAt!.add(rideGrace));

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return Booking(
      id: doc.id,
      rideId: data['rideId'] as String? ?? '',
      driverId: data['driverId'] as String? ?? '',
      driverName: data['driverName'] as String? ?? '',
      passengerId: data['passengerId'] as String? ?? '',
      passengerName: data['passengerName'] as String? ?? '',
      passengerPhone: data['passengerPhone'] as String? ?? '',
      route: data['route'] as String? ?? '',
      time: data['time'] as String? ?? '',
      departAt: (data['departAt'] as Timestamp?)?.toDate(),
      price: (data['pricePerSeat'] as num?)?.toInt() ?? 0,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      status: data['status'] as String? ?? 'booked',
      cancelledBy: data['cancelledBy'] as String? ?? '',
      cancelReason: data['cancelReason'] as String? ?? '',
      payMethod: data['payMethod'] as String? ?? PayMethod.cash,
      payStatus: data['payStatus'] as String? ?? 'unpaid',
      paidAt: (data['paidAt'] as Timestamp?)?.toDate(),
      refundedAt: (data['refundedAt'] as Timestamp?)?.toDate(),
      arrivedAt: (data['arrivedAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Firestore: reviews/{bookingId}_{fromUid}
class Review {
  final String from;
  final String fromName;
  final String to;
  final int stars;
  final String comment;
  final DateTime? createdAt;

  Review({
    required this.from,
    required this.fromName,
    required this.to,
    required this.stars,
    this.comment = '',
    this.createdAt,
  });

  factory Review.fromMap(Map<String, dynamic> d) => Review(
    from: d['from'] as String? ?? '',
    fromName: d['fromName'] as String? ?? '',
    to: d['to'] as String? ?? '',
    stars: (d['stars'] as num?)?.toInt() ?? 0,
    comment: d['comment'] as String? ?? '',
    createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
  );
}

/// Firestore: bookings/{bookingId}/messages/{id}
class ChatMessage {
  final String id;
  final String from;
  final String text;
  final DateTime? at; // null = abhi server tak nahi pahuncha (🕓)
  final bool read; // doosre ne parh liya (✓✓)

  ChatMessage({
    required this.id,
    required this.from,
    required this.text,
    this.at,
    this.read = false,
  });

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return ChatMessage(
      id: doc.id,
      from: d['from'] as String? ?? '',
      text: d['text'] as String? ?? '',
      at: (d['at'] as Timestamp?)?.toDate(),
      read: d['read'] as bool? ?? false,
    );
  }
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Today", "Tomorrow", "Yesterday", ya "Mon 24 Nov"
String dayText(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
}

/// "8:30 AM"
String clockText(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "24 Nov 2026, 8:30 AM"
String fullDateText(DateTime d) =>
    '${d.day} ${_months[d.month - 1]} ${d.year}, ${clockText(d)}';
