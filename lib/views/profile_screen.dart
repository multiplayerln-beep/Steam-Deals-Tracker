import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/game_preference.dart';
import '../state/session_controller.dart';
import 'login_screen.dart';

/// Profil pengguna + pengaturan Game Preferences (kategori favorit).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final SessionController _session = SessionController.instance;
  final TextEditingController _customCtrl = TextEditingController();
  String? _customError;

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  Future<void> _addCustom() async {
    final error = await _session.addCustomCategory(_customCtrl.text);
    if (!mounted) return;
    setState(() => _customError = error);
    if (error == null) _customCtrl.clear();
  }

  Future<void> _openLogin() async {
    // Tamu yang ingin masuk, atau pengguna yang ingin ganti akun
    // (sesi lama tetap aktif sampai login baru berhasil).
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => const LoginScreen(allowGuest: false),
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Logout?'),
        content: const Text(
          'Kamu akan keluar dari akun ini. Preferensimu tetap tersimpan '
          'di perangkat dan kembali saat kamu masuk lagi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Tutup semua layar di atas AuthGate, lalu akhiri sesi: AuthGate
    // otomatis menampilkan layar Login.
    Navigator.of(context).popUntil((route) => route.isFirst);
    await _session.logout();
  }

  Widget _buildAccountCard() {
    final profile = _session.profile;
    final loggedIn = _session.isLoggedIn;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.blueAccent,
                  child: loggedIn
                      ? Text(
                          profile?.initial ?? '?',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.person_outline, size: 32),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _session.displayName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loggedIn ? '@${profile?.username}' : 'Belum masuk akun',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      if (loggedIn && profile != null)
                        Text(
                          'Terdaftar sejak ${DateFormat('d MMM yyyy').format(profile.createdAt)}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (loggedIn)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openLogin,
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Ganti Akun'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _confirmLogout,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                      ),
                      icon: const Icon(Icons.logout),
                      label: const Text('Logout'),
                    ),
                  ),
                ],
              )
            else ...[
              const Text(
                'Kamu memakai mode tamu. Preferensi tersimpan di perangkat ini '
                'saja. Masuk untuk memisahkan preferensi per akun.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _openLogin,
                      icon: const Icon(Icons.login),
                      label: const Text('Masuk / Daftar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _confirmLogout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Keluar'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreferences() {
    final pref = _session.preference;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.interests, color: Colors.blueAccent),
                SizedBox(width: 8),
                Text(
                  'Game Preferences',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Pilih kategori favoritmu. Game yang cocok akan muncul di '
              'blok "Rekomendasi Untukmu" di Beranda, tepat di bawah '
              'All-Time Low Deals.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final category in GameCategories.catalog)
                  FilterChip(
                    label: Text(category.label),
                    selected: pref.selected.contains(category.label),
                    onSelected: (_) => _session.toggleCategory(category.label),
                  ),
              ],
            ),
            if (pref.customCategories.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Kategori buatanmu',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final label in pref.customCategories)
                    InputChip(
                      label: Text(label),
                      selected: pref.selected.contains(label),
                      onSelected: (_) => _session.toggleCategory(label),
                      onDeleted: () => _session.removeCustomCategory(label),
                      deleteButtonTooltipMessage: 'Hapus kategori',
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _customCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustom(),
                    onChanged: (_) {
                      if (_customError != null) {
                        setState(() => _customError = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Tambah kategori',
                      hintText: 'mis. Horror',
                      errorText: _customError,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _addCustom,
                  child: const Text('Tambah'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${pref.selected.length} kategori dipilih',
                  style: const TextStyle(color: Colors.grey),
                ),
                TextButton(
                  onPressed: pref.isEmpty ? null : _session.clearSelection,
                  child: const Text('Hapus semua pilihan'),
                ),
              ],
            ),
            const Divider(),
            const Text(
              'Kategori bawaan dicocokkan dengan genre resmi Steam. Kategori '
              'buatanmu juga dicari di judul dan deskripsi game.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListenableBuilder(
        listenable: _session,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildAccountCard(),
              const SizedBox(height: 12),
              _buildPreferences(),
            ],
          );
        },
      ),
    );
  }
}
