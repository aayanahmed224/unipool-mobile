import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';
import '../user_data.dart';
import 'contact_service.dart';

/// Firebase Authentication + users/{uid} profile documents.
class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final CollectionReference<Map<String, dynamic>> _users =
      FirebaseFirestore.instance.collection('users');

  static User? get firebaseUser => _auth.currentUser;

  /// Is din se pehle bane accounts (purane test accounts) par email
  /// verification lazmi nahi; naye accounts ko pehle email verify karni hai.
  static final verifyRequiredSince = DateTime.utc(2026, 11, 20);

  // ---------- Validation (signup form) ----------

  static final _emailRe = RegExp(
    r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*\.[a-zA-Z]{2,}$",
  );

  static String? validateEmail(String? v) {
    final e = (v ?? '').trim();
    if (e.isEmpty) return 'Enter your email';
    if (!_emailRe.hasMatch(e))
      return 'Enter a valid email, like name@gmail.com';
    return null;
  }

  /// Kam az kam 8 characters, ek letter aur ek number
  static String? validatePassword(String? v) {
    final p = v ?? '';
    if (p.isEmpty) return 'Enter a password';
    if (p.length < 8) return 'Use at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(p)) return 'Add at least one letter';
    if (!RegExp(r'\d').hasMatch(p)) return 'Add at least one number';
    return null;
  }

  static String? validateName(String? v) {
    final n = (v ?? '').trim();
    if (n.length < 3) return 'Enter your full name';
    if (!RegExp(r"^[A-Za-z .'-]+$").hasMatch(n)) {
      return 'Use letters only';
    }
    return null;
  }

  static String? validatePhone(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Enter your mobile number';
    if (ContactService.normalize(t) == null) {
      return 'Enter a number like 0300 1234567';
    }
    return null;
  }

  // ---------- Accounts ----------

  /// Naya account: email par verification link, number sirf is account ka.
  static Future<AppUser> signUp({
    required String name,
    required String email,
    required String password,
    required bool isDriver,
    required String phone,
    String vehicle = '',
    String vehicleType = 'bike',
    String gender = '',
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user!;
    try {
      // Number kisi aur ka ho to account wapas mita do
      await ContactService.setMyPhone(user.uid, phone);
    } catch (e) {
      await user.delete().catchError((_) {});
      rethrow;
    }
    await user.updateDisplayName(name);
    await user.sendEmailVerification().catchError((_) {});

    final appUser = AppUser(
      uid: user.uid,
      name: name,
      email: email,
      isDriver: isDriver,
      vehicle: vehicle,
      bike: vehicleType == 'bike' ? vehicle : '',
      car: vehicleType == 'car' ? vehicle : '',
      gender: gender,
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

  /// Google se login. Profile pehle se ho to wo, warna null (naya user:
  /// [completeProfile] se role / number lena hai).
  static Future<AppUser?> signInWithGoogle() async {
    await _auth.signInWithCredential(await _googleCredential());
    return loadCurrentProfile();
  }

  static bool _googleReady = false;

  /// Phone ka apna Google account chooser (browser nahi khulta)
  static Future<AuthCredential> _googleCredential() async {
    final g = GoogleSignIn.instance;
    if (!_googleReady) {
      await g.initialize(serverClientId: googleWebClientId);
      _googleReady = true;
    }
    try {
      final account = await g.authenticate(scopeHint: const ['email']);
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw FirebaseAuthException(code: 'google-no-token');
      }
      return GoogleAuthProvider.credential(idToken: idToken);
    } on GoogleSignInException catch (e) {
      throw FirebaseAuthException(
        code: e.code == GoogleSignInExceptionCode.canceled
            ? 'canceled'
            : 'google-failed',
        message: e.description,
      );
    }
  }

  /// Google wale naye user ka profile (role, number, gender, vehicle)
  static Future<AppUser> completeProfile({
    required bool isDriver,
    required String phone,
    String vehicle = '',
    String vehicleType = 'bike',
    String gender = '',
    String? name,
  }) async {
    final user = _auth.currentUser!;
    await ContactService.setMyPhone(user.uid, phone);
    final appUser = AppUser(
      uid: user.uid,
      name: (name ?? user.displayName ?? '').trim().isEmpty
          ? 'UniPool user'
          : (name ?? user.displayName)!.trim(),
      email: user.email ?? '',
      isDriver: isDriver,
      vehicle: vehicle,
      bike: vehicleType == 'bike' ? vehicle : '',
      car: vehicleType == 'car' ? vehicle : '',
      gender: gender,
    );
    await _users.doc(user.uid).set(appUser.toMap());
    return (await loadCurrentProfile()) ?? appUser;
  }

  /// Naya email/password account jiski email abhi verify nahi hui
  static bool get needsEmailVerification {
    final u = _auth.currentUser;
    if (u == null || u.emailVerified) return false;
    final isPassword = u.providerData.any((p) => p.providerId == 'password');
    final created = u.metadata.creationTime;
    return isPassword &&
        created != null &&
        !created.toUtc().isBefore(verifyRequiredSince);
  }

  static bool get usesPassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  /// Zaroori kaam (jaise number badalna) se pehle dobara pehchaan:
  /// password, ya Google wale user ke liye Google.
  static Future<void> confirmIdentity({String password = ''}) async {
    final u = _auth.currentUser!;
    if (usesPassword) {
      await u.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: u.email!, password: password),
      );
    } else {
      await u.reauthenticateWithCredential(await _googleCredential());
    }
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

  /// Email verify hui ya nahi (server se taaza)
  static Future<bool> reloadVerified() async {
    await _auth.currentUser?.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

  static Future<void> signOut() async {
    // Agli dafa Google account dobara chun sakein
    if (_googleReady) await GoogleSignIn.instance.signOut().catchError((_) {});
    await _auth.signOut();
  }

  /// Password reset link email par (Firebase Auth, free).
  static Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// University save karta hai ('' = koi nahi).
  static Future<void> updateUniversity(String uid, String university) =>
      _users.doc(uid).update({'university': university});

  /// Ek hi account: rider mode <-> driver mode. Driver mode ke liye gaari
  /// chahiye (pehli dafa [vehicle] do).
  static Future<AppUser> switchMode(
    AppUser user, {
    required bool toDriver,
    String vehicle = '',
    String vehicleType = 'bike',
  }) async {
    final v = vehicle.trim();
    if (toDriver && v.isNotEmpty) {
      await _users.doc(user.uid).update({
        'isDriver': true,
        'vehicle': v,
        vehicleType: v,
      });
      return user.copyWith(
        isDriver: true,
        vehicle: v,
        bike: vehicleType == 'bike' ? v : null,
        car: vehicleType == 'car' ? v : null,
      );
    }
    await _users.doc(user.uid).update({'isDriver': toDriver});
    return user.copyWith(isDriver: toDriver);
  }

  /// Profile > Vehicles: bike aur car alag ('' = nahi)
  static Future<AppUser> updateVehicles(
    AppUser user, {
    required String bike,
    required String car,
  }) async {
    await _users.doc(user.uid).update({
      'bike': bike.trim(),
      'car': car.trim(),
      'vehicle': bike.trim().isNotEmpty ? bike.trim() : car.trim(),
    });
    return user.copyWith(
      bike: bike.trim(),
      car: car.trim(),
      vehicle: bike.trim().isNotEmpty ? bike.trim() : car.trim(),
    );
  }

  static Future<void> updateGender(String uid, String gender) =>
      _users.doc(uid).update({'gender': gender});

  /// Profile photo save karta hai ('' = photo hata do).
  static Future<void> updatePhoto(String uid, String base64Jpeg) =>
      _users.doc(uid).update({'photo': base64Jpeg});

  static Future<void> resendVerificationEmail() async {
    await _auth.currentUser?.sendEmailVerification();
  }

  /// FirebaseAuthException ko user-friendly message mein badalta hai.
  static String friendlyError(Object e) {
    if (e is PhoneTakenException) return e.toString();
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'Email address is not valid.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Invalid Email or Password!';
        case 'email-already-in-use':
          return 'An account already exists with this email. Log in instead.';
        case 'account-exists-with-different-credential':
          return 'This email already has an account. Log in with your password.';
        case 'weak-password':
          return 'Password is too weak. Use 8+ characters with letters and numbers.';
        case 'network-request-failed':
          return 'No internet connection.';
        case 'missing-email':
          return 'Enter your email address.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again later.';
        case 'google-failed':
        case 'google-no-token':
          return 'Google sign-in did not work. Try again or use email.';
        case 'web-context-canceled':
        case 'canceled':
          return 'Sign-in cancelled.';
        case 'operation-not-allowed':
          return 'Google sign-in is not turned on yet.';
        case 'requires-recent-login':
          return 'Please log in again and retry.';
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
