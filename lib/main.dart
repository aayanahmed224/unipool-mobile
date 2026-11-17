import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth_screen.dart';
import 'home_dashboard.dart';
import 'services/auth_service.dart';
import 'user_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android par config android/app/google-services.json se aati hai
  await Firebase.initializeApp();
  runApp(const UniPoolApp());
}

/// App khulte hi check karta hai: user pehle se logged in hai to seedha
/// Dashboard, warna Login screen.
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
        return user == null ? const AuthScreen() : HomeDashboard(user: user);
      },
    );
  }
}

class UniPoolApp extends StatelessWidget {
  const UniPoolApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UniPool Mobile',
      // TASK 02 (Req 1 & 2): Global ThemeData, Primary Color, Scaffold Background & AppBar Theme
      theme: ThemeData(
        primaryColor: Colors.green[800],
        scaffoldBackgroundColor: const Color(0xFFF4F7F5),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.green[800],
          // Global white title text
          titleTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        // TASK 02 (Req 5): Defining global textTheme to access via Theme.of(context).textTheme
        textTheme: const TextTheme(
          titleMedium: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B5E20),
          ),
        ),
      ),
      home: const StartupGate(),
    );
  }
}
