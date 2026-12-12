import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import '../models/user_session.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Autentikasi LOKAL (tanpa server): akun dan sesi disimpan di perangkat
/// lewat shared_preferences. Password tidak disimpan polos, melainkan
/// di-hash dengan PBKDF2-HMAC-SHA256 beserta salt acak per akun.
///
/// Catatan: ini cukup untuk tugas/pengujian lokal. Aplikasi produksi
/// sebaiknya memakai server autentikasi dan penyimpanan aman
/// (mis. flutter_secure_storage) untuk token sesi.
class AuthService {
  static const String _usersKey = 'auth_users_v1';
  static const String _sessionKey = 'auth_session_v1';
  static const int _iterations = 5000;

  /// Akun contoh agar mudah diuji di emulator.
  static const String demoUsername = 'demo';
  static const String demoPassword = 'demo123';
  static const String demoDisplayName = 'Akun Demo';

  // ---------- Validasi ----------
  static String normalizeUsername(String value) => value.trim().toLowerCase();

  static String? validateUsername(String? value) {
    final v = normalizeUsername(value ?? '');
    if (v.isEmpty) return 'Username wajib diisi';
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(v)) {
      return 'Username 3–20 karakter: huruf, angka, atau _';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Password wajib diisi';
    if (v.length < 6) return 'Password minimal 6 karakter';
    return null;
  }

  static String? validateDisplayName(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Nama wajib diisi';
    if (v.length < 2 || v.length > 30) return 'Nama 2–30 karakter';
    return null;
  }

  // ---------- Penyimpanan akun ----------
  Future<Map<String, dynamic>> _readUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Data rusak: dianggap belum ada akun.
    }
    return {};
  }

  Future<void> _writeUsers(Map<String, dynamic> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_usersKey, jsonEncode(users));
  }

  Future<UserProfile> _createAccount({
    required String username,
    required String displayName,
    required String password,
  }) async {
    final users = await _readUsers();
    final salt = _randomSalt();
    final createdAt = DateTime.now();
    users[username] = {
      'displayName': displayName,
      'createdAt': createdAt.toIso8601String(),
      'salt': base64Encode(salt),
      'hash': _hashPassword(password, salt),
    };
    await _writeUsers(users);
    return UserProfile(
      username: username,
      displayName: displayName,
      createdAt: createdAt,
    );
  }

  /// Membuat akun demo jika belum ada.
  Future<void> ensureDemoAccount() async {
    final users = await _readUsers();
    if (users.containsKey(demoUsername)) return;
    await _createAccount(
      username: demoUsername,
      displayName: demoDisplayName,
      password: demoPassword,
    );
  }

  Future<UserProfile> register({
    required String username,
    required String displayName,
    required String password,
  }) async {
    final nameError = validateUsername(username);
    if (nameError != null) throw AuthException(nameError);
    final displayError = validateDisplayName(displayName);
    if (displayError != null) throw AuthException(displayError);
    final passError = validatePassword(password);
    if (passError != null) throw AuthException(passError);

    final key = normalizeUsername(username);
    final users = await _readUsers();
    if (users.containsKey(key)) {
      throw const AuthException('Username sudah dipakai, pilih yang lain');
    }
    return _createAccount(
      username: key,
      displayName: displayName.trim(),
      password: password,
    );
  }

  Future<UserProfile> login(String username, String password) async {
    final key = normalizeUsername(username);
    final users = await _readUsers();
    final entry = users[key];
    // Pesan yang sama untuk "username tidak ada" dan "password salah"
    // agar tidak membocorkan username mana yang terdaftar.
    const failure = AuthException('Username atau password salah');
    if (entry is! Map) throw failure;

    try {
      final salt = base64Decode(entry['salt'].toString());
      final expected = entry['hash'].toString();
      if (!_constantTimeEquals(_hashPassword(password, salt), expected)) {
        throw failure;
      }
    } on FormatException {
      throw failure;
    }

    return UserProfile(
      username: key,
      displayName: entry['displayName']?.toString() ?? key,
      createdAt:
          DateTime.tryParse(entry['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Future<UserProfile?> findProfile(String username) async {
    final key = normalizeUsername(username);
    final users = await _readUsers();
    final entry = users[key];
    if (entry is! Map) return null;
    return UserProfile(
      username: key,
      displayName: entry['displayName']?.toString() ?? key,
      createdAt:
          DateTime.tryParse(entry['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  // ---------- Sesi ----------
  Future<void> saveSession(UserSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }

  Future<UserSession?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return UserSession.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Sesi rusak: dianggap tidak ada.
    }
    return null;
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  // ---------- Hash password (PBKDF2-HMAC-SHA256) ----------
  List<int> _randomSalt() {
    final random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256));
  }

  String _hashPassword(String password, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(password));
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.from(u);
    for (var i = 1; i < _iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return base64Encode(result);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
