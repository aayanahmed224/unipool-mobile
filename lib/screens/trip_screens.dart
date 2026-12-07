import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../services/auth_service.dart';
import '../services/contact_service.dart';
import '../services/place_service.dart';
import '../services/ride_service.dart';
import '../services/social_service.dart';
import '../theme.dart';
import '../user_data.dart';
import '../widgets/bits.dart';
import '../widgets/booking_sheet.dart';
import '../widgets/user_avatar.dart';
import 'account_screens.dart';
import '../widgets/map_tiles.dart';

// ======================================================================
// Chat
// ======================================================================

/// Rider aur driver ki chat (har booking ki alag).
class ChatScreen extends StatefulWidget {
  final Booking booking;
  final AppUser me;

  const ChatScreen({super.key, required this.booking, required this.me});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  late final _stream = ChatService.watch(widget.booking.id);

  bool get _iAmDriver => widget.me.uid == widget.booking.driverId;
  String get _otherName =>
      _iAmDriver ? widget.booking.passengerName : widget.booking.driverName;
  String get _otherUid =>
      _iAmDriver ? widget.booking.passengerId : widget.booking.driverId;

  static const _quick = [
    'I am at the pickup point',
    'Running 5 minutes late',
    'On my way',
    'Where are you?',
  ];

  @override
  void initState() {
    super.initState();
    ChatService.openBookingId = widget.booking.id;
  }

  @override
  void dispose() {
    if (ChatService.openBookingId == widget.booking.id) {
      ChatService.openBookingId = null;
    }
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? text]) async {
    final t = (text ?? _ctrl.text).trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    try {
      await ChatService.send(widget.booking.id, widget.me.uid, t);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthService.friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = _otherName.isEmpty
        ? (_iAmDriver ? 'Rider' : 'Driver')
        : _otherName;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        actions: [
          IconButton(
            tooltip: 'Report',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () => showReportSheet(
              context,
              me: widget.me,
              againstUid: _otherUid,
              againstName: name,
              bookingId: widget.booking.id,
            ),
          ),
        ],
        title: Row(
          children: [
            UserAvatar(uid: _otherUid, name: name, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: text.titleMedium),
                  Text(
                    widget.booking.route,
                    style: text.bodyMedium?.copyWith(fontSize: 12.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _stream,
              builder: (context, snap) {
                final msgs = snap.data ?? const <ChatMessage>[];
                // Screen khuli hai = doosre ke messages parh liye
                if (msgs.isNotEmpty) {
                  ChatService.markRead(widget.booking.id, widget.me.uid, msgs);
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (msgs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Say hello to $name. Messages are only between the two of you.',
                        textAlign: TextAlign.center,
                        style: text.bodyMedium,
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[msgs.length - 1 - i];
                    return _Bubble(msg: m, mine: m.from == widget.me.uid);
                  },
                );
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final q in _quick)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(q),
                      onPressed: () => _send(q),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Message',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                    tooltip: 'Send',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage msg;
  final bool mine;

  const _Bubble({required this.msg, required this.mine});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Appear(
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: mine ? AppColors.pine : AppColors.card,
            border: mine ? null : Border.all(color: AppColors.line),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                msg.text,
                style: GoogleFonts.barlow(
                  fontSize: 15.5,
                  color: mine ? Colors.white : AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    msg.at == null ? '' : clockText(msg.at!),
                    style: GoogleFonts.barlow(
                      fontSize: 11,
                      color: mine ? Colors.white70 : AppColors.slate,
                    ),
                  ),
                  // WhatsApp jaise: 🕓 bhej rahe, ✓ pahunch gaya, ✓✓ parh liya
                  if (mine) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: msg.at == null
                          ? 'Sending'
                          : msg.read
                          ? 'Read'
                          : 'Sent',
                      child: Icon(
                        msg.at == null
                            ? Icons.schedule
                            : msg.read
                            ? Icons.done_all
                            : Icons.done,
                        size: 15,
                        color: msg.read
                            ? const Color(0xFF9BF0C0)
                            : Colors.white70,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================================
// Live location (inDrive jaisa)
// ======================================================================

class LiveLocationScreen extends StatefulWidget {
  final Booking booking;
  final AppUser me;
  final RidePool? ride;

  const LiveLocationScreen({
    super.key,
    required this.booking,
    required this.me,
    this.ride,
  });

  @override
  State<LiveLocationScreen> createState() => _LiveLocationScreenState();
}

class _LiveLocationScreenState extends State<LiveLocationScreen> {
  final _map = MapController();
  StreamSubscription<Position>? _posSub;
  LatLng? _me;
  String? _error;
  bool _followed = false;
  late bool _arrived = widget.booking.driverArrived;
  bool _arriving = false;

  /// Pickup se itne km ke andar driver aa jaye to rider ko khud bata do
  static const _arriveKm = 0.15;

  bool get _iAmDriver => widget.me.uid == widget.booking.driverId;
  String get _otherUid =>
      _iAmDriver ? widget.booking.passengerId : widget.booking.driverId;
  String get _otherName =>
      (_iAmDriver ? widget.booking.passengerName : widget.booking.driverName)
          .split(' ')
          .first;

  late final _other = LiveService.watch(widget.booking.id, _otherUid);

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final first = await PlaceService.currentLocation();
    if (!mounted) return;
    if (first == null) {
      setState(
        () => _error = 'Turn on location and allow UniPool to use it to share where you are.',
      );
      return;
    }
    _update(first);
    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((p) => _update(LatLng(p.latitude, p.longitude)));
  }

  void _update(LatLng p) {
    setState(() => _me = p);
    LiveService.share(widget.booking.id, widget.me.uid, p).catchError((_) {});
    final pickup = widget.ride?.start;
    if (_iAmDriver &&
        !_arrived &&
        pickup != null &&
        PlaceService.km(p, pickup) <= _arriveKm) {
      _markArrived(auto: true);
    }
  }

  Future<void> _markArrived({bool auto = false}) async {
    if (_arrived || _arriving) return;
    _arriving = true;
    try {
      await RideService.markArrived(widget.booking);
      if (!mounted) return;
      setState(() => _arrived = true);
      final first = widget.booking.passengerName.split(' ').first;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            auto
                ? 'You reached the pickup. $first has been told you are here.'
                : '$first has been told you are here.',
          ),
        ),
      );
    } catch (_) {
      // Dobara koshish agli location par
    } finally {
      _arriving = false;
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    LiveService.stop(widget.booking.id, widget.me.uid);
    super.dispose();
  }

  void _fit(LatLng? other) {
    final pts = [?_me, ?other, ?widget.ride?.start];
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
      return;
    }
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: pts,
        padding: const EdgeInsets.all(70),
        maxZoom: 16,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pickup = widget.ride?.start;

    return Scaffold(
      appBar: AppBar(title: const Text('Live location')),
      body: StreamBuilder<(LatLng, DateTime?)?>(
        stream: _other,
        builder: (context, snap) {
          final other = snap.data?.$1;
          final otherAt = snap.data?.$2;
          if (!_followed && _me != null && (other != null || pickup != null)) {
            _followed = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _fit(other));
          }
          String status;
          if (other == null) {
            status =
                '$_otherName is not sharing right now. They see you as soon as they open Live location.';
          } else {
            final ago = otherAt == null
                ? 'just now'
                : '${DateTime.now().difference(otherAt).inMinutes} min ago';
            final dist = _me == null
                ? ''
                : _distText(PlaceService.km(_me!, other));
            status = '$_otherName is $dist away. Updated $ago.';
          }

          return Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _me ?? pickup ?? const LatLng(33.75, 72.79),
                  initialZoom: 14,
                ),
                children: [
                  const MapTiles(),
                  MarkerLayer(
                    markers: [
                      if (pickup != null)
                        Marker(
                          point: pickup,
                          width: 40,
                          height: 40,
                          child: const Icon(
                            Icons.location_on,
                            color: AppColors.signal,
                            size: 38,
                          ),
                        ),
                      if (other != null)
                        Marker(
                          point: other,
                          width: 46,
                          height: 46,
                          child: _PersonDot(
                            color: AppColors.danger,
                            icon: _iAmDriver ? Icons.hail : Icons.two_wheeler,
                          ),
                        ),
                      if (_me != null)
                        Marker(
                          point: _me!,
                          width: 46,
                          height: 46,
                          child: _PersonDot(
                            color: AppColors.pine,
                            icon: Icons.my_location,
                          ),
                        ),
                    ],
                  ),
                  const MapCredit(),
                ],
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 10),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.circle, size: 12, color: AppColors.pine),
                          const SizedBox(width: 6),
                          Text('You', style: text.bodyMedium),
                          const SizedBox(width: 16),
                          const Icon(
                            Icons.circle,
                            size: 12,
                            color: AppColors.danger,
                          ),
                          const SizedBox(width: 6),
                          Text(_otherName, style: text.bodyMedium),
                          const SizedBox(width: 16),
                          const Icon(
                            Icons.location_on,
                            size: 14,
                            color: AppColors.signal,
                          ),
                          const SizedBox(width: 4),
                          Text('Pickup', style: text.bodyMedium),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(_error ?? status, style: text.titleMedium),
                      const SizedBox(height: 6),
                      Text(
                        'Your location is shared only while this screen is open.',
                        style: text.bodyMedium?.copyWith(fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _fit(other),
                              icon: const Icon(Icons.center_focus_strong),
                              label: const Text('Show both'),
                            ),
                          ),
                          if (_iAmDriver) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _arrived ? null : _markArrived,
                                icon: Icon(
                                  _arrived
                                      ? Icons.check
                                      : Icons.where_to_vote_outlined,
                                ),
                                label: Text(
                                  _arrived ? 'Rider told' : "I'm here",
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _distText(double km) =>
      km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
}

class _PersonDot extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _PersonDot({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    );
  }
}

// ======================================================================
// Payment (rider) + receipt
// ======================================================================

/// Rider: driver ka JazzCash / Easypaisa / bank account dekhe, paise bheje,
/// phir "I have paid".
Future<void> showPaySheet(BuildContext context, Booking booking) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _PaySheet(booking: booking),
  );
}

class _PaySheet extends StatefulWidget {
  final Booking booking;

  const _PaySheet({required this.booking});

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final _payout = ContactService.driverPayout(widget.booking.rideId);
  late String _method = widget.booking.payMethod;
  bool _busy = false;

  Future<void> _paid() async {
    setState(() => _busy = true);
    try {
      await RideService.markPaymentSent(widget.booking, _method);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Thanks. The driver will confirm and you get a receipt.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthService.friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final b = widget.booking;

    return FutureBuilder<Map<String, String>>(
      future: _payout,
      builder: (context, snap) {
        final payout = snap.data ?? const {};
        final hasAccount = (payout['number'] ?? '').isNotEmpty;
        final accountMethod = payout['method'] ?? '';

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pay Rs ${b.price}', style: text.headlineMedium),
              const SizedBox(height: 4),
              Text('To ${b.driverName} for ${b.route}', style: text.bodyMedium),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in PayMethod.all)
                    ChoiceChip(
                      avatar: Icon(payIcon(m), size: 18),
                      label: Text(PayMethod.label(m)),
                      selected: _method == m,
                      onSelected: (_) => setState(() => _method = m),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_method == PayMethod.cash)
                Text(
                  'Give Rs ${b.price} in cash to the driver at pickup. Tap below after paying so the driver can confirm.',
                  style: text.bodyLarge,
                )
              else if (snap.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (!hasAccount)
                Text(
                  'The driver has not added a ${PayMethod.label(_method)} account. Ask in chat, or pay in cash.',
                  style: text.bodyLarge,
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Driver\'s ${PayMethod.label(accountMethod)} account',
                        style: text.bodyMedium,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              payout['number']!,
                              style: GoogleFonts.barlowSemiCondensed(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy number',
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: payout['number']!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Number copied')),
                              );
                            },
                          ),
                        ],
                      ),
                      if ((payout['title'] ?? '').isNotEmpty)
                        Text(
                          'Account title: ${payout['title']}',
                          style: text.bodyLarge,
                        ),
                      if (accountMethod != _method) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Note: the driver uses ${PayMethod.label(accountMethod)}.',
                          style: text.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                'UniPool does not hold any money. You pay the driver directly.',
                style: text.bodyMedium?.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _busy ? null : _paid,
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('I have paid'),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Payment ki receipt (share bhi ho sakti hai)
class ReceiptScreen extends StatelessWidget {
  final Booking booking;

  /// true = refund slip (ride cancel hui, paise wapas)
  final bool refund;

  const ReceiptScreen({super.key, required this.booking, this.refund = false});

  String get _plain {
    final b = booking;
    if (refund) {
      return [
        'UniPool refund slip ${b.refundNo}',
        'For receipt: ${b.receiptNo}',
        'Route: ${b.route}',
        if (b.departAt != null) 'Ride: ${fullDateText(b.departAt!)}',
        'Refunded to: ${b.passengerName}',
        'Refunded by: ${b.driverName}',
        'Amount: Rs ${b.price}',
        if (b.refundedAt != null) 'Refunded: ${fullDateText(b.refundedAt!)}',
        if (b.cancelReason.isNotEmpty) 'Reason: ${b.cancelReason}',
      ].join('\n');
    }
    return [
      'UniPool receipt ${b.receiptNo}',
      'Route: ${b.route}',
      if (b.departAt != null) 'Ride: ${fullDateText(b.departAt!)}',
      'Rider: ${b.passengerName}',
      'Driver: ${b.driverName}',
      'Amount: Rs ${b.price}',
      'Paid by: ${PayMethod.label(b.payMethod)}',
      if (b.paidAt != null) 'Confirmed: ${fullDateText(b.paidAt!)}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final b = booking;

    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(k, style: text.bodyMedium)),
          Expanded(child: Text(v, style: text.titleMedium)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(refund ? 'Refund slip' : 'Receipt')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Appear(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        refund ? Icons.assignment_return : Icons.verified,
                        color: AppColors.pine,
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          refund ? 'Refund sent' : 'Payment received',
                          style: text.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Rs ${b.price}',
                    style: GoogleFonts.barlowSemiCondensed(
                      fontSize: 44,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const Divider(height: 28),
                  if (refund) ...[
                    row('Refund no.', b.refundNo),
                    row('For receipt', b.receiptNo),
                  ] else
                    row('Receipt no.', b.receiptNo),
                  row('Route', b.route),
                  if (b.departAt != null)
                    row('Ride', fullDateText(b.departAt!)),
                  row(refund ? 'Refunded to' : 'Rider', b.passengerName),
                  row(refund ? 'Refunded by' : 'Driver', b.driverName),
                  row('Paid by', PayMethod.label(b.payMethod)),
                  if (refund && b.refundedAt != null)
                    row('Refunded', fullDateText(b.refundedAt!))
                  else if (!refund && b.paidAt != null)
                    row('Confirmed', fullDateText(b.paidAt!)),
                  if (refund && b.cancelReason.isNotEmpty)
                    row('Reason', b.cancelReason),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () =>
                SharePlus.instance.share(ShareParams(text: _plain)),
            icon: const Icon(Icons.share),
            label: Text(refund ? 'Share refund slip' : 'Share receipt'),
          ),
        ],
      ),
    );
  }
}

// ======================================================================
// Review
// ======================================================================

Future<bool?> showReviewSheet(
  BuildContext context, {
  required Booking booking,
  required AppUser me,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReviewSheet(booking: booking, me: me),
  );
}

class _ReviewSheet extends StatefulWidget {
  final Booking booking;
  final AppUser me;

  const _ReviewSheet({required this.booking, required this.me});

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  int _stars = 5;
  final _ctrl = TextEditingController();
  bool _busy = false;

  bool get _iAmDriver => widget.me.uid == widget.booking.driverId;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ReviewService.submit(
        booking: widget.booking,
        from: widget.me,
        toUid: _iAmDriver
            ? widget.booking.passengerId
            : widget.booking.driverId,
        stars: _stars,
        comment: _ctrl.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthService.friendlyError(e))));
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = _iAmDriver
        ? widget.booking.passengerName
        : widget.booking.driverName;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Rate ${name.split(' ').first}', style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(widget.booking.route, style: text.bodyMedium),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    iconSize: 42,
                    onPressed: () => setState(() => _stars = i),
                    icon: AnimatedScale(
                      scale: i <= _stars ? 1.1 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        i <= _stars
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: AppColors.signal,
                      ),
                    ),
                  ),
              ],
            ),
            Center(
              child: Text(
                const [
                  '',
                  'Bad',
                  'Not great',
                  'Okay',
                  'Good',
                  'Excellent',
                ][_stars],
                style: text.titleMedium,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Anything others should know? (optional)',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: const Text('Submit review'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kisi ke saare reviews
class ReviewsScreen extends StatelessWidget {
  final String uid;
  final String name;

  const ReviewsScreen({super.key, required this.uid, required this.name});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text('Reviews for ${name.split(' ').first}')),
      body: FutureBuilder<List<Review>>(
        future: ReviewService.reviewsOf(uid),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return Center(
              child: Text('No reviews yet.', style: text.bodyLarge),
            );
          }
          final avg = list.fold<int>(0, (s, r) => s + r.stars) / list.length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  Text(
                    avg.toStringAsFixed(1),
                    style: GoogleFonts.barlowSemiCondensed(
                      fontSize: 48,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(
                    Icons.star_rounded,
                    color: AppColors.signal,
                    size: 36,
                  ),
                  const SizedBox(width: 8),
                  Text('${list.length} reviews', style: text.bodyLarge),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < list.length; i++)
                Appear(
                  index: i,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            for (var s = 1; s <= 5; s++)
                              Icon(
                                s <= list[i].stars
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 18,
                                color: AppColors.signal,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                list[i].fromName,
                                style: text.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (list[i].comment.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(list[i].comment, style: text.bodyLarge),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
