class Game {
  final int id; // CheapShark gameID
  final String title;
  final int originalPrice; // rupiah
  final int discountPercent;
  final int finalPrice; // rupiah
  final int
  historicalLow; // Harga termurah sepanjang masa, rupiah (0 = belum diketahui)
  final String endsIn;
  final String thumbnail;
  final String genre;
  final String sysReq;
  final List<String> os;

  // Data tambahan dari API
  final String steamAppId;
  final String ratingText;
  final DateTime? lastChange;

  // Harga dalam USD (dari CheapShark), dipakai saat region diganti ke USD
  final double usdFinal;
  final double usdOriginal;
  final double usdHistoricalLow;

  /// True jika harga rupiah berasal dari harga resmi Steam Indonesia,
  /// false jika hanya perkiraan dari kurs tetap.
  final bool priceIsSteam;

  /// Hasil perbandingan harga sekarang dengan harga termurah sepanjang masa,
  /// dihitung dalam USD (satuan yang sama). Null = tidak diketahui.
  final bool? atlFlag;

  Game({
    required this.id,
    required this.title,
    required this.originalPrice,
    required this.discountPercent,
    required this.finalPrice,
    required this.historicalLow,
    required this.endsIn,
    required this.thumbnail,
    required this.genre,
    required this.sysReq,
    required this.os,
    this.steamAppId = '',
    this.ratingText = '',
    this.lastChange,
    this.usdFinal = 0,
    this.usdOriginal = 0,
    this.usdHistoricalLow = 0,
    this.priceIsSteam = false,
    this.atlFlag,
  });

  /// True jika harga sekarang sama dengan (atau lebih murah dari) harga
  /// termurah yang pernah tercatat.
  bool get isAllTimeLow =>
      atlFlag ?? (historicalLow > 0 && finalPrice <= historicalLow);

  Game copyWith({
    int? originalPrice,
    int? discountPercent,
    int? finalPrice,
    int? historicalLow,
    String? genre,
    String? sysReq,
    List<String>? os,
    double? usdHistoricalLow,
    bool? priceIsSteam,
    bool? atlFlag,
  }) {
    return Game(
      id: id,
      title: title,
      originalPrice: originalPrice ?? this.originalPrice,
      discountPercent: discountPercent ?? this.discountPercent,
      finalPrice: finalPrice ?? this.finalPrice,
      historicalLow: historicalLow ?? this.historicalLow,
      endsIn: endsIn,
      thumbnail: thumbnail,
      genre: genre ?? this.genre,
      sysReq: sysReq ?? this.sysReq,
      os: os ?? this.os,
      steamAppId: steamAppId,
      ratingText: ratingText,
      lastChange: lastChange,
      usdFinal: usdFinal,
      usdOriginal: usdOriginal,
      usdHistoricalLow: usdHistoricalLow ?? this.usdHistoricalLow,
      priceIsSteam: priceIsSteam ?? this.priceIsSteam,
      atlFlag: atlFlag ?? this.atlFlag,
    );
  }

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      id: json['id'],
      title: json['title'],
      originalPrice: json['original_price'],
      discountPercent: json['discount_percent'],
      finalPrice: json['final_price'],
      historicalLow: json['historical_low'],
      endsIn: json['ends_in'],
      thumbnail: json['thumbnail'],
      genre: json['genre'],
      sysReq: json['sys_req'],
      os: List<String>.from(json['os'] ?? []),
    );
  }
}
