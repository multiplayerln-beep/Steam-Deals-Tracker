/// Satu kategori game. [keywords] dicocokkan dengan genre resmi Steam.
class GameCategory {
  final String label;
  final List<String> keywords;
  final bool isCustom;

  const GameCategory({
    required this.label,
    required this.keywords,
    this.isCustom = false,
  });
}

/// Daftar kategori bawaan (sesuai nama genre di Steam).
class GameCategories {
  GameCategories._();

  static const List<GameCategory> catalog = [
    GameCategory(label: 'Action', keywords: ['action']),
    GameCategory(label: 'Adventure', keywords: ['adventure']),
    GameCategory(label: 'RPG', keywords: ['rpg']),
    GameCategory(label: 'Indie', keywords: ['indie']),
    GameCategory(label: 'Strategy', keywords: ['strategy']),
    GameCategory(label: 'Simulation', keywords: ['simulation']),
    GameCategory(label: 'Racing', keywords: ['racing']),
    GameCategory(label: 'Sports', keywords: ['sports']),
    GameCategory(label: 'Casual', keywords: ['casual']),
    GameCategory(
      label: 'Massively Multiplayer',
      keywords: ['massively multiplayer'],
    ),
    GameCategory(label: 'Free to Play', keywords: ['free to play']),
  ];

  static GameCategory? findInCatalog(String label) {
    final lower = label.trim().toLowerCase();
    for (final category in catalog) {
      if (category.label.toLowerCase() == lower) return category;
    }
    return null;
  }
}

/// Preferensi kategori game milik satu pemilik (pengguna atau tamu).
class GamePreference {
  static const int maxCustom = 10;

  /// Label kategori yang sedang aktif (bawaan maupun buatan sendiri).
  final Set<String> selected;

  /// Kategori buatan pengguna (tetap tersimpan walau sedang dinonaktifkan).
  final List<String> customCategories;

  const GamePreference({
    this.selected = const {},
    this.customCategories = const [],
  });

  bool get isEmpty => selected.isEmpty;

  /// Kategori aktif sebagai objek [GameCategory].
  List<GameCategory> get activeCategories {
    final result = <GameCategory>[];
    for (final label in selected) {
      final fromCatalog = GameCategories.findInCatalog(label);
      if (fromCatalog != null) {
        result.add(fromCatalog);
      } else {
        result.add(
          GameCategory(
            label: label,
            keywords: [label.toLowerCase()],
            isCustom: true,
          ),
        );
      }
    }
    return result;
  }

  /// Tanda unik isi preferensi; berubah jika pilihan berubah.
  String get signature => (selected.toList()..sort()).join('|');

  GamePreference copyWith({
    Set<String>? selected,
    List<String>? customCategories,
  }) {
    return GamePreference(
      selected: selected ?? this.selected,
      customCategories: customCategories ?? this.customCategories,
    );
  }

  /// Mengembalikan pesan error, atau null jika nama kategori valid.
  String? validateCustomLabel(String raw) {
    final label = raw.trim();
    if (label.isEmpty) return 'Nama kategori tidak boleh kosong';
    if (label.length < 2 || label.length > 20) {
      return 'Nama kategori 2–20 karakter';
    }
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9 &\-]*$').hasMatch(label)) {
      return 'Gunakan huruf, angka, spasi, & atau -';
    }
    final lower = label.toLowerCase();
    final exists =
        GameCategories.findInCatalog(label) != null ||
        customCategories.any((c) => c.toLowerCase() == lower);
    if (exists) return 'Kategori "$label" sudah ada';
    if (customCategories.length >= maxCustom) {
      return 'Maksimal $maxCustom kategori buatan sendiri';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'selected': selected.toList(),
    'custom': customCategories,
  };

  factory GamePreference.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic value) =>
        value is List ? value.map((e) => e.toString()).toList() : <String>[];
    return GamePreference(
      selected: strings(json['selected']).toSet(),
      customCategories: strings(json['custom']),
    );
  }
}
