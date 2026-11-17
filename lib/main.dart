import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'screens/intro_screen.dart';
import 'theme.dart';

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
      home: const IntroScreen(),
    );
  }
}
