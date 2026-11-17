import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'screens/auth_screen.dart';
import 'screens/main_shell.dart';
import 'services/auth_service.dart';
import 'theme.dart';
import 'user_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android par config android/app/google-services.json se aati hai
  await Firebase.initializeApp();
  runApp(const UniPoolApp());
}

class UniPoolApp extends StatelessWidget {
  const UniPoolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniPool',
      theme: buildAppTheme(),
      home: const StartupGate(),
    );
  }
}

/// App khulte hi check karta hai: user pehle se logged in hai to seedha
/// rides wali screen, warna Login screen.
class StartupGate extends StatelessWidget {
  const StartupGate({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppUser?>(
      future: AuthService.loadCurrentProfile().catchError((_) => null),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        return user == null ? const AuthScreen() : MainShell(user: user);
      },
    );
  }
}
