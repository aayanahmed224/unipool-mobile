import 'package:flutter/material.dart';

import 'user_data.dart';
import 'auth_screen.dart';
import 'services/auth_service.dart';
import 'services/ride_service.dart';

class HomeDashboard extends StatefulWidget {
  final AppUser user;

  const HomeDashboard({super.key, required this.user});

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  // Firestore se real-time rides ka stream (sirf ek dafa banta hai)
  late final Stream<List<RidePool>> _ridesStream = RideService.watchRides();
  int _userCount = 0;
  final Set<String> _bookingInProgress = {};

  @override
  void initState() {
    super.initState();
    _loadUserCount();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUserCount() async {
    try {
      final count = await RideService.countUsers();
      if (mounted) setState(() => _userCount = count);
    } catch (_) {
      // Stats optional hain, error par 0 hi dikhayenge
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _bookSeat(RidePool ride) async {
    setState(() => _bookingInProgress.add(ride.id));
    try {
      await RideService.bookSeat(ride: ride, passenger: widget.user);
      _showMessage('Seat booked with ${ride.driverName}!');
    } on BookingException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _bookingInProgress.remove(ride.id));
    }
  }

  Future<void> _deleteRide(RidePool ride) async {
    try {
      await RideService.deleteRide(ride.id);
      _showMessage('Your ride has been removed.');
    } catch (e) {
      _showMessage(AuthService.friendlyError(e));
    }
  }

  Future<void> _logout() async {
    await AuthService.signOut();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AuthScreen()),
    );
  }

  // Interactive Dialog: Sirf Driver ke liye Nayi Ride Offer karne ka popup
  void _showAddRideDialog() {
    final user = widget.user;
    // Driver ki registered vehicle default hogi (e.g. Honda CG 125)
    String defaultVehicle = user.vehicle.isNotEmpty
        ? user.vehicle
        : 'Honda CG 125';

    final routeCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: '08:00 AM');
    final vehicleCtrl = TextEditingController(text: defaultVehicle);
    final seatsCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(text: '100');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Offer a New Campus Ride'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: routeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Route (e.g., NewCity to COMSATS Wah)',
                ),
              ),
              TextField(
                controller: timeCtrl,
                decoration: const InputDecoration(labelText: 'Departure Time'),
              ),
              TextField(
                controller: vehicleCtrl,
                decoration: const InputDecoration(labelText: 'Vehicle Name'),
              ),
              TextField(
                controller: seatsCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Available Seats'),
              ),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Fuel Share (Rs.)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green[800]),
            onPressed: () async {
              if (routeCtrl.text.trim().isEmpty) return;
              final seats = int.tryParse(seatsCtrl.text) ?? 1;
              final price = int.tryParse(priceCtrl.text) ?? 100;
              Navigator.pop(context);
              try {
                await RideService.addRide(
                  RidePool(
                    driverId: user.uid,
                    driverName: user.name,
                    route: routeCtrl.text.trim(),
                    time: timeCtrl.text.trim(),
                    vehicle: vehicleCtrl.text.trim(),
                    seatsLeft: seats < 1 ? 1 : seats,
                    pricePerSeat: price < 0 ? 0 : price,
                  ),
                );
                _showMessage('New Ride Published Successfully!');
              } catch (e) {
                _showMessage(AuthService.friendlyError(e));
              }
            },
            child: const Text(
              'Post Ride',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    // Check ke current logged-in user Driver hai ya Student
    final bool isDriver = user.isDriver;

    // TASK 01: Main screen using Scaffold
    return Scaffold(
      // TASK 01 & 02: AppBar with Custom Logo Badge, Project Title & User Name
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          // Custom UniPool App Logo Badge inside AppBar
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.alt_route_rounded,
              color: Colors.green[900],
              size: 24,
            ),
          ),
        ),
        title: Text('UniPool - ${user.name.split(' ')[0]}'),
        actions: [
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      // Firestore se live rides: koi bhi change ho, screen khud update hogi
      body: StreamBuilder<List<RidePool>>(
        stream: _ridesStream,
        builder: (context, snapshot) {
          final rides = snapshot.data ?? const <RidePool>[];
          final query = _searchQuery.toLowerCase();
          final filteredRides = rides
              .where(
                (r) =>
                    r.route.toLowerCase().contains(query) ||
                    r.driverName.toLowerCase().contains(query),
              )
              .toList();

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            // TASK 01: Column widget to organize important project information
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // TASK 02 (Req 3): Heading with fontSize 24, bold fontWeight, and suitable color
                Text(
                  'Welcome, ${user.name}!',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.green[900],
                  ),
                ),
                const SizedBox(height: 6),

                // TASK 02 (Req 4): Paragraph with fontSize 16 and appropriate text color (Dynamic by Role)
                Text(
                  isDriver
                      ? 'Driver Mode: Publish your daily route to COMSATS Wah and split fuel expenses with fellow students.'
                      : 'Student Mode: Find and book affordable rides across Taxila, Wah Cantt, and COMSATS Campus in real time.',
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.black54,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),

                // TASK 01: Display Map Image using Image widget + Live Route Overlay
                Container(
                  width: double.infinity,
                  height: 175,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: const Color(0xFFE8F5E9),
                    border: Border.all(
                      color: Colors.green.shade400,
                      width: 1.5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 6,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        'https://images.unsplash.com/photo-1526778548025-fa2f459cd5c1?auto=format&fit=crop&w=1000&q=80',
                        fit: BoxFit.cover,
                        color: Colors.black.withValues(alpha: 0.35),
                        colorBlendMode: BlendMode.darken,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(color: Colors.blueGrey[800]);
                        },
                      ),
                      Positioned(
                        top: 10,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green[900],
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: const [
                              Icon(
                                Icons.my_location,
                                color: Colors.lightGreenAccent,
                                size: 14,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'LIVE CAMPUS RADAR',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16),
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(
                                    Icons.trip_origin,
                                    color: Colors.blue,
                                    size: 22,
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Taxila / Wah',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              Expanded(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Divider(
                                        color: Colors.green[800],
                                        thickness: 2,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.green[100],
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        isDriver
                                            ? Icons.two_wheeler
                                            : Icons.directions_car,
                                        color: Colors.green[900],
                                        size: 18,
                                      ),
                                    ),
                                    Expanded(
                                      child: Divider(
                                        color: Colors.green[800],
                                        thickness: 2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(
                                    Icons.location_on,
                                    color: Colors.red,
                                    size: 24,
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'COMSATS Wah',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          color: Colors.black54,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                user.isVerified
                                    ? Icons.verified
                                    : Icons.info_outline,
                                color: Colors.lightGreenAccent,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                user.isVerified
                                    ? 'Verified COMSATS Member (${user.roleLabel})'
                                    : 'Standard Member (${user.roleLabel})',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // TASK 02 (Req 5): Using Theme.of(context).textTheme for section title
                Text(
                  'Live UniPool Statistics',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),

                // TASK 01: Row widget to display project data, statistics, and features
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 4),
                          ],
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.directions_car,
                              color: Colors.green,
                              size: 28,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${rides.length} Rides',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Text(
                              'Active',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 4),
                          ],
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.people,
                              color: Colors.blue,
                              size: 28,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$_userCount Users',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Text(
                              'Registered',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 4),
                          ],
                        ),
                        child: Column(
                          children: const [
                            Icon(Icons.savings, color: Colors.orange, size: 28),
                            SizedBox(height: 4),
                            Text(
                              '50% Saved',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Fuel Cost',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Interactive Search Bar
                TextField(
                  controller: _searchCtrl,
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val;
                    });
                  },
                  decoration: InputDecoration(
                    hintText: 'Search route (e.g., Taxila, Wah) or driver...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Section Title based on Role
                Text(
                  isDriver
                      ? 'Active Campus Ride Pools (Driver View)'
                      : 'Available Campus Rides to Book',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),

                // Loading / error / empty states
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Could not load rides: ${AuthService.friendlyError(snapshot.error!)}',
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                else if (filteredRides.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No rides found yet.',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),

                // Rides List: Driver ko "Book" button nahi dikhega!
                ...filteredRides.map((ride) {
                  final bool isMyOwnRide = ride.driverId == user.uid;
                  final bool isBooking = _bookingInProgress.contains(ride.id);

                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.green[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isMyOwnRide
                            ? Colors.green.shade700
                            : Colors.green.shade300,
                        width: isMyOwnRide ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          color: Colors.red,
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ride.route,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Driver: ${ride.driverName} (${ride.vehicle})',
                                style: const TextStyle(
                                  color: Colors.black87,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                'Time: ${ride.time} • Rs. ${ride.pricePerSeat}/seat • ${ride.seatsLeft} Seats Left',
                                style: TextStyle(
                                  color: Colors.green[900],
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ROLE CHECK: Agar Driver hai toh Book button NAHI aayega
                        if (isDriver)
                          isMyOwnRide
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green[800],
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'Your Ride',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Cancel Ride',
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.red,
                                      ),
                                      onPressed: () => _deleteRide(ride),
                                    ),
                                  ],
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: Colors.green.shade400,
                                    ),
                                  ),
                                  child: Text(
                                    '${ride.seatsLeft} Left',
                                    style: TextStyle(
                                      color: Colors.green[900],
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                        else
                          // Agar Student (Passenger) hai toh "Book" button show hoga
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ride.seatsLeft > 0
                                  ? Colors.green[800]
                                  : Colors.grey,
                            ),
                            onPressed: ride.seatsLeft > 0 && !isBooking
                                ? () => _bookSeat(ride)
                                : null,
                            child: Text(
                              ride.seatsLeft > 0 ? 'Book' : 'Full',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                  );
                }),

                const SizedBox(height: 12),

                // TASK 02 (Expected Output): Bottom Action Button according to Role
                if (isDriver)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _showAddRideDialog,
                      icon: const Icon(Icons.add_road, color: Colors.white),
                      label: const Text(
                        'Offer a New Campus Ride',
                        style: TextStyle(fontSize: 17, color: Colors.white),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Tap "Book" on any available ride above to reserve your seat!',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.event_seat, color: Colors.white),
                      label: const Text(
                        'Select a Ride Above to Book Seat',
                        style: TextStyle(fontSize: 16, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
