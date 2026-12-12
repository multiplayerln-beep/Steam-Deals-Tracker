import '../models/game.dart';
import '../models/game_preference.dart';
import 'steam_store_service.dart';

/// Game yang cocok dengan preferensi, beserta alasan kecocokannya.
class RecommendedGame {
  final Game game;
  final int score; // jumlah kategori preferensi yang cocok
  final List<String> matched;
  final int order; // urutan asli di daftar promo (menjaga urutan deal rating)

  RecommendedGame({
    required this.game,
    required this.score,
    required this.matched,
    required this.order,
  });
}

/// Mencocokkan game dengan preferensi kategori pengguna.
///
/// Aturan:
///  1. Kategori bawaan dan buatan sendiri dicocokkan dengan GENRE resmi Steam
///     (sama persis, tanpa membedakan huruf besar/kecil).
///  2. Kategori buatan sendiri yang tidak ada di genre Steam (mis. "Horror")
///     juga dicari sebagai KATA UTUH di judul dan deskripsi singkat game.
///  3. Semakin banyak kategori yang cocok, semakin tinggi skor.
class RecommendationService {
  final SteamStoreService _steam;

  RecommendationService({SteamStoreService? steam})
    : _steam = steam ?? SteamStoreService();

  /// Daftar label kategori yang cocok (kosong = tidak cocok).
  static List<String> matchedCategories(
    GamePreference preference, {
    required List<String> genres,
    required String title,
    String description = '',
  }) {
    final genreSet = genres.map((g) => g.trim().toLowerCase()).toSet();
    final text = '$title $description';
    final matched = <String>[];

    for (final category in preference.activeCategories) {
      var ok = category.keywords.any(genreSet.contains);
      if (!ok && category.isCustom) {
        ok = category.keywords.any(
          (k) => RegExp(
            r'\b' + RegExp.escape(k) + r'\b',
            caseSensitive: false,
          ).hasMatch(text),
        );
      }
      if (ok) matched.add(category.label);
    }
    return matched;
  }

  /// Memeriksa satu kelompok game. Genre diambil dari Steam Store API
  /// (hasilnya di-cache, jadi pemeriksaan ulang tidak memanggil jaringan).
  Future<List<RecommendedGame>> evaluate(
    List<Game> batch,
    GamePreference preference, {
    int startIndex = 0,
  }) async {
    if (preference.isEmpty || batch.isEmpty) return const [];

    final details = await Future.wait(
      batch.map((g) => _steam.fetchDetails(g.steamAppId)),
    );

    final found = <RecommendedGame>[];
    for (var i = 0; i < batch.length; i++) {
      final d = details[i];
      if (d == null) continue; // genre tidak diketahui: tidak bisa dicocokkan
      final matched = matchedCategories(
        preference,
        genres: d.genres,
        title: batch[i].title,
        description: d.shortDescription,
      );
      if (matched.isEmpty) continue;
      found.add(
        RecommendedGame(
          game: batch[i].copyWith(genre: d.genres.join(', ')),
          score: matched.length,
          matched: matched,
          order: startIndex + i,
        ),
      );
    }
    return found;
  }
}
