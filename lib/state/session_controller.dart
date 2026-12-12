import 'package:flutter/foundation.dart';

import '../models/game_preference.dart';
import '../models/user_profile.dart';
import '../models/user_session.dart';
import '../services/auth_service.dart';
import '../services/preference_service.dart';

/// Pusat status sesi + preferensi untuk seluruh aplikasi.
///
/// Dipakai lewat [ListenableBuilder] (bawaan Flutter, tanpa paket tambahan):
/// setiap perubahan memanggil notifyListeners() sehingga layar yang
/// mendengarkan ikut diperbarui. Semua perubahan langsung disimpan ke lokal.
class SessionController extends ChangeNotifier {
  static final SessionController instance = SessionController();

  final AuthService _auth;
  final PreferenceService _preferences;

  SessionController({AuthService? auth, PreferenceService? preferences})
    : _auth = auth ?? AuthService(),
      _preferences = preferences ?? PreferenceService();

  bool _ready = false;
  UserSession? _session;
  UserProfile? _profile;
  GamePreference _preference = const GamePreference();

  bool get isReady => _ready;
  bool get hasSession => _session != null;
  bool get isLoggedIn => _session != null && !_session!.isGuest;
  bool get isGuest => _session != null && _session!.isGuest;
  UserProfile? get profile => _profile;
  GamePreference get preference => _preference;
  String get ownerKey => _session?.ownerKey ?? UserSession.guestKey;

  String get displayName =>
      _profile?.displayName ?? (isGuest ? 'Tamu' : 'Belum masuk');

  /// Berubah jika akun atau pilihan kategori berubah.
  String get preferenceSignature => '$ownerKey::${_preference.signature}';

  /// Dipanggil sekali saat aplikasi dibuka: memulihkan sesi dari penyimpanan.
  Future<void> init() async {
    await _auth.ensureDemoAccount();
    final saved = await _auth.loadSession();
    if (saved != null && !saved.isGuest) {
      final profile = await _auth.findProfile(saved.username!);
      if (profile == null) {
        // Akun sudah tidak ada: sesi dibatalkan.
        await _auth.clearSession();
      } else {
        _session = saved;
        _profile = profile;
      }
    } else if (saved != null) {
      _session = saved;
    }
    _preference = await _preferences.load(ownerKey);
    _ready = true;
    notifyListeners();
  }

  // ---------- Sesi ----------
  Future<void> login(String username, String password) async {
    final profile = await _auth.login(username, password);
    await _startSession(UserSession.user(profile.username), profile);
  }

  Future<void> register({
    required String username,
    required String displayName,
    required String password,
  }) async {
    final profile = await _auth.register(
      username: username,
      displayName: displayName,
      password: password,
    );
    await _startSession(UserSession.user(profile.username), profile);
  }

  Future<void> continueAsGuest() => _startSession(UserSession.guest(), null);

  Future<void> logout() async {
    await _auth.clearSession();
    _session = null;
    _profile = null;
    _preference = const GamePreference();
    notifyListeners();
  }

  Future<void> _startSession(UserSession session, UserProfile? profile) async {
    await _auth.saveSession(session);
    _session = session;
    _profile = profile;
    _preference = await _preferences.load(session.ownerKey);
    notifyListeners();
  }

  // ---------- Preferensi kategori ----------
  Future<void> _savePreference(GamePreference next) async {
    _preference = next;
    notifyListeners();
    await _preferences.save(ownerKey, next);
  }

  Future<void> toggleCategory(String label) {
    final next = Set<String>.of(_preference.selected);
    if (!next.remove(label)) next.add(label);
    return _savePreference(_preference.copyWith(selected: next));
  }

  /// Menambah kategori buatan sendiri (langsung aktif).
  /// Mengembalikan pesan error, atau null jika berhasil.
  Future<String?> addCustomCategory(String raw) async {
    final error = _preference.validateCustomLabel(raw);
    if (error != null) return error;
    final label = raw.trim();
    await _savePreference(
      _preference.copyWith(
        customCategories: [..._preference.customCategories, label],
        selected: {..._preference.selected, label},
      ),
    );
    return null;
  }

  Future<void> removeCustomCategory(String label) {
    return _savePreference(
      _preference.copyWith(
        customCategories: _preference.customCategories
            .where((c) => c != label)
            .toList(),
        selected: _preference.selected.where((s) => s != label).toSet(),
      ),
    );
  }

  /// Menonaktifkan semua kategori (kategori buatan sendiri tetap tersimpan).
  Future<void> clearSelection() {
    return _savePreference(_preference.copyWith(selected: <String>{}));
  }
}
