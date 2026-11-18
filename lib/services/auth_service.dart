import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../user_data.dart';

/// Firebase Authentication + users/{uid} profile documents.
class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final CollectionReference<Map<String, dynamic>> _users =
      FirebaseFirestore.instance.collection('users');

  static User? get firebaseUser => _auth.currentUser;

  /// Naya account banata hai aur Firestore mein profile save karta hai.
  /// Campus email par verification email bhi bhejta hai.
  static Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required bool isDriver,
    String vehicle = '',
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(name);

    if (isUniversityEmail(email)) {
      await user.sendEmailVerification();
    }

    final appUser = AppUser(
      uid: user.uid,
      name: name,
      email: email,
      isDriver: isDriver,
      vehicle: vehicle,
      isVerified: false, // Email verify hone ke baad true hoga
    );
    await _users.doc(user.uid).set(appUser.toMap());
    return appUser;
  }

  static Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
    final profile = await loadCurrentProfile();
    if (profile == null) {
      await signOut();
      throw FirebaseAuthException(
        code: 'profile-missing',
        message: 'Profile not found. Please create your account again.',
      );
    }
    return profile;
  }

  /// Logged-in user ka profile laata hai. Agar campus email verify ho chuki
  /// hai to "Verified Campus Member" badge (isVerified) update karta hai.
  static Future<AppUser?> loadCurrentProfile() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    await user.reload();
    final refreshed = _auth.currentUser!;
    final doc = await _users.doc(refreshed.uid).get();
    if (!doc.exists) return null;

    var appUser = AppUser.fromMap(doc.id, doc.data()!);
    final verifiedNow =
        refreshed.emailVerified && isUniversityEmail(refreshed.email ?? '');
    if (verifiedNow != appUser.isVerified) {
      await _users.doc(refreshed.uid).update({'isVerified': verifiedNow});
      appUser = appUser.copyWith(isVerified: verifiedNow);
    }
    return appUser;
  }

  static Future<void> signOut() => _auth.signOut();

  /// Password reset link email par (Firebase Auth, free).
  static Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// University save karta hai ('' = koi nahi).
  static Future<void> updateUniversity(String uid, String university) =>
      _users.doc(uid).update({'university': university});

  /// Profile photo save karta hai ('' = photo hata do).
  static Future<void> updatePhoto(String uid, String base64Jpeg) =>
      _users.doc(uid).update({'photo': base64Jpeg});

  static Future<void> resendVerificationEmail() async {
    await _auth.currentUser?.sendEmailVerification();
  }

  /// FirebaseAuthException ko user-friendly message mein badalta hai.
  static String friendlyError(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'Email address is not valid.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Invalid Email or Password!';
        case 'email-already-in-use':
          return 'An account already exists with this email.';
        case 'weak-password':
          return 'Password must be at least 6 characters.';
        case 'network-request-failed':
          return 'No internet connection.';
        case 'missing-email':
          return 'Enter your email address.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again later.';
        default:
          return e.message ?? 'Authentication failed.';
      }
    }
    if (e is FirebaseException) {
      return e.message ?? 'Something went wrong.';
    }
    return 'Something went wrong. Please try again.';
  }
}
