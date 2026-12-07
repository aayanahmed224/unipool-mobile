import 'package:flutter_test/flutter_test.dart';
import 'package:unipool/services/auth_service.dart';
import 'package:unipool/services/contact_service.dart';
import 'package:unipool/services/reminder_service.dart';
import 'package:unipool/services/vehicle_service.dart';
import 'package:unipool/user_data.dart';
import 'package:unipool/widgets/booking_card.dart';
import 'package:unipool/widgets/offer_ride_sheet.dart';

RidePool ride({
  DateTime? departAt,
  String status = 'open',
  int seats = 2,
  List<String> prefs = const [],
}) => RidePool(
  id: 'r1',
  driverId: 'd1',
  driverName: 'Ali Khan',
  from: 'Wah Cantt',
  to: 'COMSATS Wah',
  time: '8:00 AM',
  vehicle: 'Honda CG 125',
  seatsLeft: seats,
  pricePerSeat: 150,
  departAt: departAt,
  status: status,
  prefs: prefs,
);

Booking booking({
  String status = 'booked',
  DateTime? departAt,
  String driverName = '',
  int price = 0,
  String payStatus = 'unpaid',
}) => Booking(
  id: 'r1_p1',
  rideId: 'r1',
  driverId: 'd1',
  driverName: driverName,
  passengerId: 'p1',
  passengerName: 'Sara',
  route: 'Wah Cantt to COMSATS Wah',
  time: '8:00 AM',
  departAt: departAt,
  price: price,
  status: status,
  payStatus: payStatus,
);

void main() {
  group('Signup validation', () {
    test('email', () {
      expect(AuthService.validateEmail(''), isNotNull);
      expect(AuthService.validateEmail('ali@'), isNotNull);
      expect(AuthService.validateEmail('ali@gmail'), isNotNull);
      expect(AuthService.validateEmail('ali khan@gmail.com'), isNotNull);
      expect(AuthService.validateEmail('ali.khan@gmail.com'), isNull);
      expect(AuthService.validateEmail(' fa22-bcs-001@cuiwah.edu.pk '), isNull);
    });

    test('password: 8+ chars, a letter and a number', () {
      expect(AuthService.validatePassword(''), isNotNull);
      expect(AuthService.validatePassword('abc123'), isNotNull);
      expect(AuthService.validatePassword('abcdefgh'), isNotNull);
      expect(AuthService.validatePassword('12345678'), isNotNull);
      expect(AuthService.validatePassword('unipool2026'), isNull);
    });

    test('name', () {
      expect(AuthService.validateName('Al'), isNotNull);
      expect(AuthService.validateName('Ali123'), isNotNull);
      expect(AuthService.validateName("Aayan Ahmed"), isNull);
    });

    test('phone', () {
      expect(AuthService.validatePhone(''), isNotNull);
      expect(AuthService.validatePhone('12345'), isNotNull);
      expect(AuthService.validatePhone('0300 1234567'), isNull);
    });
  });

  group('Phone numbers', () {
    test('normalize Pakistani formats to +92', () {
      expect(ContactService.normalize('0300 1234567'), '+923001234567');
      expect(ContactService.normalize('0300-1234567'), '+923001234567');
      expect(ContactService.normalize('923001234567'), '+923001234567');
      expect(ContactService.normalize('+92 300 1234567'), '+923001234567');
      expect(ContactService.normalize('00923001234567'), '+923001234567');
    });

    test('rejects bad numbers', () {
      expect(ContactService.normalize(''), isNull);
      expect(ContactService.normalize('0300123'), isNull);
      expect(ContactService.normalize('+92123'), isNull);
    });

    test('pretty', () {
      expect(ContactService.pretty('+923001234567'), '0300 1234567');
      expect(ContactService.pretty('+441234567890'), '+441234567890');
    });
  });

  group('Ride expiry', () {
    test('future ride is active', () {
      final r = ride(departAt: DateTime.now().add(const Duration(hours: 2)));
      expect(r.isActive, isTrue);
      expect(r.isPast, isFalse);
    });

    test('ride stays 15 minutes after departure, then disappears', () {
      final justLeft = ride(
        departAt: DateTime.now().subtract(const Duration(minutes: 10)),
      );
      expect(justLeft.isActive, isTrue);
      final gone = ride(
        departAt: DateTime.now().subtract(const Duration(minutes: 20)),
      );
      expect(gone.isActive, isFalse);
      expect(gone.isPast, isTrue);
    });

    test('cancelled ride is not active', () {
      final r = ride(
        departAt: DateTime.now().add(const Duration(hours: 2)),
        status: 'cancelled',
      );
      expect(r.isActive, isFalse);
      expect(r.isCancelled, isTrue);
    });

    test('women-only flag', () {
      expect(ride(prefs: [RidePrefs.womenOnly]).womenOnly, isTrue);
      expect(ride().womenOnly, isFalse);
    });
  });

  group('Trip state', () {
    final future = DateTime.now().add(const Duration(hours: 3));
    final past = DateTime.now().subtract(const Duration(hours: 3));

    test('upcoming', () {
      expect(
        tripState(
          booking(departAt: future),
          ride(departAt: future),
          ridesLoaded: true,
        ),
        TripState.upcoming,
      );
    });

    test('past ride goes to history', () {
      expect(
        tripState(
          booking(departAt: past),
          ride(departAt: past),
          ridesLoaded: true,
        ),
        TripState.past,
      );
    });

    test('rider cancelled', () {
      expect(
        tripState(
          booking(status: 'cancelled'),
          ride(departAt: future),
          ridesLoaded: true,
        ),
        TripState.cancelled,
      );
    });

    test('driver cancelled the ride', () {
      expect(
        tripState(
          booking(departAt: future),
          ride(departAt: future, status: 'cancelled'),
          ridesLoaded: true,
        ),
        TripState.cancelled,
      );
    });

    test('old deleted ride counts as cancelled', () {
      expect(
        tripState(booking(), null, ridesLoaded: true),
        TripState.cancelled,
      );
    });
  });

  group('Bookings and receipts', () {
    test('old booking gets name, fare and date from the ride', () {
      final when = DateTime(2026, 11, 25, 8);
      final b = booking().fillFrom(ride(departAt: when));
      expect(b.driverName, 'Ali Khan');
      expect(b.price, 150);
      expect(b.departAt, when);
    });

    test('new booking keeps its own data', () {
      final b = booking(
        driverName: 'Bilal',
        price: 200,
        departAt: DateTime(2026),
      ).fillFrom(ride());
      expect(b.driverName, 'Bilal');
      expect(b.price, 200);
    });

    test('receipt number', () {
      expect(booking().receiptNo, 'UP-R1P1');
      expect(booking(payStatus: 'paid').isPaid, isTrue);
    });

    test('payment method labels', () {
      expect(PayMethod.label(PayMethod.jazzcash), 'JazzCash');
      expect(PayMethod.label('unknown'), 'Cash');
    });
  });

  group('Dates', () {
    test('day labels', () {
      final now = DateTime.now();
      expect(dayText(now), 'Today');
      expect(dayText(now.add(const Duration(days: 1))), 'Tomorrow');
      expect(dayText(DateTime(2026, 11, 24)), 'Tue 24 Nov');
    });

    test('clock', () {
      expect(clockText(DateTime(2026, 1, 1, 0, 5)), '12:05 AM');
      expect(clockText(DateTime(2026, 1, 1, 13, 30)), '1:30 PM');
    });
  });

  group('Posting rides', () {
    test('repeat: weekdays skips Saturday and Sunday', () {
      final fri = DateTime(2026, 11, 20, 8); // Friday
      final days = repeatDates(fri, Repeat.weekdays);
      expect(days.length, 5);
      expect(days.map((d) => d.weekday), everyElement(lessThanOrEqualTo(5)));
      expect(days[1], DateTime(2026, 11, 23, 8)); // next Monday
    });

    test('repeat: once and full week', () {
      final d = DateTime(2026, 11, 20, 8);
      expect(repeatDates(d, Repeat.once), [d]);
      expect(repeatDates(d, Repeat.week).length, 7);
    });

    test('suggested fare grows with distance, rounded to 10', () {
      expect(suggestedFare(1), 50);
      expect(suggestedFare(10) % 10, 0);
      expect(suggestedFare(20) > suggestedFare(5), isTrue);
    });
  });

  group('Refunds', () {
    test('refund number matches receipt', () {
      expect(booking(payStatus: 'refunded').isRefunded, isTrue);
      expect(booking().refundNo, 'RF-R1P1');
    });
  });

  group('Bike and car', () {
    test('vehicle type guessed from old names', () {
      expect(vehicleTypeOf('HONDA CG 125'), 'bike');
      expect(vehicleTypeOf('Yamaha YBR'), 'bike');
      expect(vehicleTypeOf('Suzuki Cultus'), 'car');
      expect(vehicleTypeOf('Toyota Corolla'), 'car');
    });

    test('ride keeps the chosen type', () {
      final r = RidePool(
        driverId: 'd',
        driverName: 'A',
        from: 'x',
        to: 'y',
        time: '8:00 AM',
        vehicle: 'Something',
        vehicleType: 'bike',
        seatsLeft: 1,
        pricePerSeat: 50,
      );
      expect(r.vehicleType, 'bike');
      expect(ride().vehicleType, 'bike'); // "Honda CG 125"
    });

    test('profile bike / car from the old vehicle field', () {
      final u = AppUser(
        uid: 'u',
        name: 'A',
        email: 'a@b.com',
        isDriver: true,
        vehicle: 'Honda CG 125',
      );
      expect(u.myBike, 'Honda CG 125');
      expect(u.myCar, '');
      final c = AppUser(
        uid: 'u',
        name: 'A',
        email: 'a@b.com',
        isDriver: true,
        car: 'Suzuki Cultus',
      );
      expect(c.myCar, 'Suzuki Cultus');
      expect(c.hasVehicle, isTrue);
    });
  });

  group('Vehicle number plate', () {
    test('normalises common ways of writing it', () {
      expect(VehicleService.normalizePlate('lea 1234'), 'LEA-1234');
      expect(VehicleService.normalizePlate('LEA-1234'), 'LEA-1234');
      expect(VehicleService.normalizePlate(' abc123 '), 'ABC-123');
    });
    test('rejects things that are not plates', () {
      expect(VehicleService.normalizePlate(''), isNull);
      expect(VehicleService.normalizePlate('Dala'), isNull);
      expect(VehicleService.normalizePlate('12345'), isNull);
      expect(VehicleService.normalizePlate('ABCDE-1'), isNull);
    });
  });

  group('Ride reminder', () {
    final now = DateTime(2026, 12, 7, 7, 0);
    final rider = AppUser(
      uid: 'p1',
      name: 'Sara',
      email: 's@b.com',
      isDriver: false,
    );
    final driver = AppUser(
      uid: 'd1',
      name: 'Ali',
      email: 'a@b.com',
      isDriver: true,
    );

    test('rider gets one 30 minutes before the ride', () {
      final at = DateTime(2026, 12, 7, 8, 0);
      final r = ReminderService.plan(
        user: rider,
        bookings: [booking(departAt: at, driverName: 'Ali Khan')],
        rides: {'r1': ride(departAt: at)},
        now: now,
      );
      expect(r.length, 1);
      expect(r.first.at, DateTime(2026, 12, 7, 7, 30));
      expect(r.first.body, contains('Ali Khan'));
    });

    test('no reminder for cancelled or too-soon rides', () {
      final soon = DateTime(2026, 12, 7, 7, 20);
      final later = DateTime(2026, 12, 7, 9, 0);
      expect(
        ReminderService.plan(
          user: rider,
          bookings: [booking(departAt: soon)],
          rides: {'r1': ride(departAt: soon)},
          now: now,
        ),
        isEmpty,
      );
      expect(
        ReminderService.plan(
          user: rider,
          bookings: [booking(departAt: later, status: 'cancelled')],
          rides: {'r1': ride(departAt: later)},
          now: now,
        ),
        isEmpty,
      );
      expect(
        ReminderService.plan(
          user: rider,
          bookings: [booking(departAt: later)],
          rides: {'r1': ride(departAt: later, status: 'cancelled')},
          now: now,
        ),
        isEmpty,
      );
    });

    test('driver gets one for their own ride with the rider count', () {
      final at = DateTime(2026, 12, 7, 8, 0);
      final r = ReminderService.plan(
        user: driver,
        bookings: [booking(departAt: at)],
        rides: {'r1': ride(departAt: at)},
        now: now,
      );
      expect(r.length, 1);
      expect(r.first.body, contains('1 rider booked'));
    });

    test('driver gets none when no seat is booked', () {
      final at = DateTime(2026, 12, 7, 8, 0);
      expect(
        ReminderService.plan(
          user: driver,
          bookings: [booking(departAt: at, status: 'cancelled')],
          rides: {'r1': ride(departAt: at)},
          now: now,
        ),
        isEmpty,
      );
    });
  });

  test('booking knows when the driver has arrived', () {
    expect(booking().driverArrived, isFalse);
    final b = Booking(
      id: 'x',
      rideId: 'r',
      driverId: 'd',
      passengerId: 'p',
      passengerName: 'S',
      route: '',
      time: '',
      arrivedAt: DateTime(2026),
    );
    expect(b.driverArrived, isTrue);
  });
}
