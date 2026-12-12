import 'package:flutter/material.dart';

import '../state/session_controller.dart';
import 'home_screen.dart';
import 'login_screen.dart';

/// Pintu masuk aplikasi: memilih layar berdasarkan status sesi.
///  - sesi belum dimuat  -> loading
///  - belum ada sesi     -> Login (bisa lanjut sebagai tamu)
///  - sudah ada sesi     -> Beranda
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionController.instance;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.isReady) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!session.hasSession) {
          return const LoginScreen(allowGuest: true);
        }
        return const HomeScreen();
      },
    );
  }
}
