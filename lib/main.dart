import 'package:flutter/material.dart';

import 'state/session_controller.dart';
import 'views/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Memulihkan sesi login & preferensi dari penyimpanan lokal
  // sebelum layar pertama ditampilkan.
  await SessionController.instance.init();
  runApp(const SteamDealsApp());
}

class SteamDealsApp extends StatelessWidget {
  const SteamDealsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Steam Deals Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(
          0xFF171D25,
        ), // Warna latar gelap Steam
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF171D25),
          elevation: 0,
        ),
        cardColor: const Color(0xFF202326),
      ),
      home: const AuthGate(),
    );
  }
}
