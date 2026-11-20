import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme.dart';

/// Round avatar: profile photo if the user has one, otherwise initials.
/// Photos are loaded once per user and kept in memory.
class UserAvatar extends StatelessWidget {
  final String uid;
  final String name;
  final double radius;

  /// Agar photo pehle se maloom ho (apna profile), to Firestore se na laayen.
  final String? photo;

  const UserAvatar({
    super.key,
    required this.uid,
    required this.name,
    this.radius = 18,
    this.photo,
  });

  static final Map<String, Future<Uint8List?>> _cache = {};

  /// Apni photo badalne ke baad purani cached copy hata dein.
  static void evict(String uid) => _cache.remove(uid);

  static Uint8List? decode(String b64) {
    if (b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  static Future<String> nameOf(String uid) async {
    try {
      final d = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      return d.data()?['name'] as String? ?? 'User';
    } catch (_) {
      return 'User';
    }
  }

  static Future<Uint8List?> _load(String uid) {
    return _cache.putIfAbsent(uid, () async {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        return decode(doc.data()?['photo'] as String? ?? '');
      } catch (_) {
        return null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (photo != null) return _circle(decode(photo!));
    if (uid.isEmpty) return _circle(null);
    return FutureBuilder<Uint8List?>(
      future: _load(uid),
      builder: (context, snap) => _circle(snap.data),
    );
  }

  Widget _circle(Uint8List? bytes) {
    if (bytes != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.mint,
        backgroundImage: MemoryImage(bytes),
      );
    }
    final big = radius > 30;
    return CircleAvatar(
      radius: radius,
      backgroundColor: big ? AppColors.pine : AppColors.mint,
      child: Text(
        _initials(name),
        style: GoogleFonts.barlowSemiCondensed(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w700,
          color: big ? Colors.white : AppColors.pine,
        ),
      ),
    );
  }
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  return parts.take(2).map((p) => p[0].toUpperCase()).join();
}
