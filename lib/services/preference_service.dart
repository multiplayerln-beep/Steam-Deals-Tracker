import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_preference.dart';

/// Menyimpan preferensi kategori per pemilik (username atau 'guest').
class PreferenceService {
  String _key(String ownerKey) => 'game_pref_v1_$ownerKey';

  Future<GamePreference> load(String ownerKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(ownerKey));
    if (raw == null || raw.isEmpty) return const GamePreference();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return GamePreference.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Data rusak: mulai dari preferensi kosong.
    }
    return const GamePreference();
  }

  Future<void> save(String ownerKey, GamePreference preference) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(ownerKey), jsonEncode(preference.toJson()));
  }
}
