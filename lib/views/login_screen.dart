import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../state/session_controller.dart';

/// Layar Masuk / Daftar.
///
/// [allowGuest] true: layar awal aplikasi (ada tombol "Lanjut sebagai tamu").
/// [allowGuest] false: dibuka dari Profil (punya tombol kembali).
class LoginScreen extends StatefulWidget {
  final bool allowGuest;

  const LoginScreen({super.key, this.allowGuest = true});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _registerMode = false;
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _setMode(bool register) {
    // Username & password yang sudah diketik dipertahankan saat ganti tab;
    // hanya pesan error validasi yang dibersihkan.
    final username = _usernameCtrl.text;
    final password = _passwordCtrl.text;
    setState(() {
      _registerMode = register;
      _error = null;
    });
    _formKey.currentState?.reset();
    _usernameCtrl.text = username;
    _passwordCtrl.text = password;
  }

  void _fillDemo() {
    setState(() {
      _registerMode = false;
      _error = null;
      _usernameCtrl.text = AuthService.demoUsername;
      _passwordCtrl.text = AuthService.demoPassword;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Jeda singkat supaya indikator loading terlihat jelas saat diuji.
      await Future.delayed(const Duration(milliseconds: 400));
      final session = SessionController.instance;
      if (_registerMode) {
        await session.register(
          username: _usernameCtrl.text,
          displayName: _displayNameCtrl.text,
          password: _passwordCtrl.text,
        );
      } else {
        await session.login(_usernameCtrl.text, _passwordCtrl.text);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selamat datang, ${session.displayName}!')),
      );
      // Dibuka dari Profil: kembali. Sebagai layar awal: AuthGate yang
      // otomatis mengganti layar ke Beranda.
      if (Navigator.of(context).canPop()) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Terjadi kesalahan. Coba lagi.';
        _loading = false;
      });
    }
  }

  Future<void> _continueAsGuest() async {
    await SessionController.instance.continueAsGuest();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.allowGuest
          ? null
          : AppBar(title: const Text('Masuk / Daftar')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.local_offer,
                      size: 56,
                      color: Colors.blueAccent,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Steam Deals Tracker',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _registerMode
                          ? 'Buat akun baru'
                          : 'Masuk untuk menyimpan preferensi game',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Masuk')),
                        ButtonSegment(value: true, label: Text('Daftar')),
                      ],
                      selected: {_registerMode},
                      onSelectionChanged: _loading
                          ? null
                          : (selection) => _setMode(selection.first),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _usernameCtrl,
                      enabled: !_loading,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: AuthService.validateUsername,
                    ),
                    if (_registerMode) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _displayNameCtrl,
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama tampilan',
                          prefixIcon: Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: AuthService.validateDisplayName,
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passwordCtrl,
                      enabled: !_loading,
                      obscureText: _obscure,
                      textInputAction: _registerMode
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_registerMode) _submit();
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Tampilkan' : 'Sembunyikan',
                          icon: Icon(
                            _obscure ? Icons.visibility : Icons.visibility_off,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (value) {
                        if (_registerMode) {
                          return AuthService.validatePassword(value);
                        }
                        return (value == null || value.isEmpty)
                            ? 'Password wajib diisi'
                            : null;
                      },
                    ),
                    if (_registerMode) ...[
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmCtrl,
                        enabled: !_loading,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Ulangi password',
                          prefixIcon: Icon(Icons.lock_reset),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) => value != _passwordCtrl.text
                            ? 'Password tidak sama'
                            : null,
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_error!)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _submit,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_registerMode ? 'Daftar' : 'Masuk'),
                    ),
                    if (widget.allowGuest) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _loading ? null : _continueAsGuest,
                        child: const Text('Lanjut sebagai tamu'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.science_outlined, size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Akun demo untuk pengujian:\ndemo / demo123',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: _loading ? null : _fillDemo,
                            child: const Text('Isi otomatis'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
