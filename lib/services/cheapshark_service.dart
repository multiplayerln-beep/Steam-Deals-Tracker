import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/game.dart';
import 'steam_store_service.dart';

/// Kurs tetap yang dipakai seluruh aplikasi (CheapShark memberi harga USD).
const double kUsdToIdr = 16000.0;

/// Harga terkini sebuah game (di Steam, atau toko termurah jika tidak ada).
class StorePrice {
  final double priceUsd;
  final int discountPercent;
  final double? cheapestEverUsd;
  final String steamAppId;

  StorePrice({
    required this.priceUsd,
    required this.discountPercent,
    this.cheapestEverUsd,
    this.steamAppId = '',
  });
}

/// Hasil pencarian game berdasarkan judul.
class GameSearchResult {
  final int gameId;
  final String steamAppId;
  final String title;
  final String thumb;
  final double cheapestUsd;

  GameSearchResult({
    required this.gameId,
    required this.steamAppId,
    required this.title,
    required this.thumb,
    required this.cheapestUsd,
  });
}

class CheapSharkService {
  static const String _base = 'https://www.cheapshark.com/api/1.0';
  static const Duration _timeout = Duration(seconds: 15);
  static const Duration _cacheTtl = Duration(minutes: 5);

  static List<Game>? _cache;
  static DateTime? _cacheTime;

  /// Daftar promo Steam terbaru, lengkap dengan harga termurah sepanjang masa.
  Future<List<Game>> fetchSteamDeals({bool forceRefresh = false}) async {
    final cached = _cache;
    final cachedAt = _cacheTime;
    if (!forceRefresh &&
        cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _cacheTtl) {
      return cached;
    }

    final response = await http
        .get(Uri.parse('$_base/deals?storeID=1&pageSize=30&onSale=1'))
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw Exception('Gagal memuat data Steam API (${response.statusCode})');
    }

    final List<dynamic> data = jsonDecode(response.body);
    final games = _parseDeals(data);

    final enriched = await _enrich(games);
    _cache = enriched;
    _cacheTime = DateTime.now();
    return enriched;
  }

  /// Satu halaman daftar game Steam (halaman dimulai dari 0).
  /// [onSaleOnly]: true = hanya yang sedang diskon, false = semua game.
  /// [title]: opsional, untuk pencarian berdasarkan judul.
  Future<List<Game>> fetchDealsPage({
    int page = 0,
    int pageSize = 30,
    bool onSaleOnly = false,
    String sortBy = 'Deal Rating',
    String? title,
  }) async {
    final params = <String, String>{
      'storeID': '1',
      'pageNumber': '$page',
      'pageSize': '$pageSize',
      'sortBy': sortBy,
    };
    if (onSaleOnly) params['onSale'] = '1';
    if (title != null && title.trim().isNotEmpty)
      params['title'] = title.trim();

    final uri = Uri.https('www.cheapshark.com', '/api/1.0/deals', params);
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat data (${response.statusCode})');
    }

    final decoded = jsonDecode(response.body);
    final data = decoded is List ? decoded : <dynamic>[];
    return _enrich(_parseDeals(data));
  }

  /// Mengubah JSON dari endpoint /deals menjadi daftar Game.
  List<Game> _parseDeals(List<dynamic> data) {
    final games = <Game>[];

    for (final raw in data) {
      if (raw is! Map) continue;
      final json = Map<String, dynamic>.from(raw);

      final gameId = int.tryParse(json['gameID']?.toString() ?? '');
      if (gameId == null) continue;

      final saleUsd = double.tryParse(json['salePrice']?.toString() ?? '') ?? 0;
      final normalUsd =
          double.tryParse(json['normalPrice']?.toString() ?? '') ?? 0;
      final savings = double.tryParse(json['savings']?.toString() ?? '') ?? 0;
      final dealRating =
          double.tryParse(json['dealRating']?.toString() ?? '') ?? 0;

      final lastChangeRaw = json['lastChange'];
      DateTime? lastChange;
      if (lastChangeRaw is num) {
        lastChange = DateTime.fromMillisecondsSinceEpoch(
          lastChangeRaw.toInt() * 1000,
        );
      }

      games.add(
        Game(
          id: gameId,
          title: json['title']?.toString() ?? 'Unknown Game',
          originalPrice: (normalUsd * kUsdToIdr).round(),
          discountPercent: savings.round(),
          finalPrice: (saleUsd * kUsdToIdr).round(),
          historicalLow:
              0, // diisi dari data harga termurah (_attachHistoricalLow)
          endsIn: 'Deal rating: ${dealRating.toStringAsFixed(1)}/10',
          thumbnail: json['thumb']?.toString() ?? '',
          genre: '-', // diisi dari Steam Store API
          sysReq: '', // diisi dari Steam Store API
          os: const [],
          steamAppId: json['steamAppID']?.toString() ?? '',
          ratingText: _buildRatingText(json),
          lastChange: lastChange,
          usdFinal: saleUsd,
          usdOriginal: normalUsd,
        ),
      );
    }
    return games;
  }

  String _buildRatingText(Map<String, dynamic> json) {
    final parts = <String>[];
    final steamText = json['steamRatingText']?.toString() ?? '';
    final steamPercent = json['steamRatingPercent']?.toString() ?? '';
    if (steamText.isNotEmpty && steamText != 'null') {
      parts.add(
        steamPercent.isNotEmpty && steamPercent != '0'
            ? 'Steam: $steamText ($steamPercent%)'
            : 'Steam: $steamText',
      );
    }
    final meta = int.tryParse(json['metacriticScore']?.toString() ?? '') ?? 0;
    if (meta > 0) parts.add('Metacritic: $meta');
    return parts.join(' • ');
  }

  /// Mengisi harga termurah sepanjang masa (cheapestPriceEver) dari CheapShark.
  Future<List<Game>> _attachHistoricalLow(List<Game> games) async {
    if (games.isEmpty) return games;

    final ids = games.map((g) => g.id).toList();
    final chunks = <List<int>>[];
    for (var i = 0; i < ids.length; i += 25) {
      final end = i + 25 > ids.length ? ids.length : i + 25;
      chunks.add(ids.sublist(i, end));
    }

    // Semua chunk diminta bersamaan; chunk yang gagal dilewati saja.
    final results = await Future.wait(
      chunks.map((chunk) async {
        try {
          return await _lookupGames(chunk);
        } catch (_) {
          return <int, Map<String, dynamic>>{};
        }
      }),
    );

    final lows = <int, double>{};
    for (final map in results) {
      map.forEach((id, value) {
        final ever = value['cheapestPriceEver'];
        if (ever is Map) {
          final price = double.tryParse(ever['price']?.toString() ?? '');
          if (price != null) lows[id] = price;
        }
      });
    }

    return games.map((g) {
      final low = lows[g.id];
      if (low == null) return g;
      final lowIdr = (low * kUsdToIdr).round();
      return g.copyWith(
        historicalLow: lowIdr,
        usdHistoricalLow: low,
        // Dibandingkan dalam satuan yang sama (USD) sebelum harga rupiah
        // diganti dengan harga resmi Steam Indonesia.
        atlFlag: lowIdr >= g.finalPrice,
      );
    }).toList();
  }

  /// Melengkapi daftar game: harga termurah sepanjang masa (CheapShark) dan
  /// harga resmi Steam Indonesia dalam rupiah (Steam), diminta bersamaan.
  Future<List<Game>> _enrich(List<Game> games) async {
    if (games.isEmpty) return games;
    final steamFuture = SteamStoreService().fetchIdrPrices(
      games.map((g) => g.steamAppId).toList(),
    );
    final withLow = await _attachHistoricalLow(games);
    final prices = await steamFuture; // tidak pernah melempar error
    if (prices.isEmpty) return withLow;

    return withLow.map((g) {
      final p = prices[g.steamAppId];
      if (p == null) return g;
      // Harga termurah (perkiraan) diskalakan dengan rasio harga Steam
      // Indonesia terhadap harga dollar yang dikonversi kurs tetap.
      final newLow = (g.historicalLow > 0 && g.finalPrice > 0)
          ? (g.historicalLow * p.finalIdr / g.finalPrice).round()
          : g.historicalLow;
      return g.copyWith(
        originalPrice: p.initialIdr,
        finalPrice: p.finalIdr,
        discountPercent: p.discountPercent,
        historicalLow: newLow,
        priceIsSteam: true,
      );
    }).toList();
  }

  /// GET /games?ids=a,b,c (maks. 25 id) -> peta gameID -> data game.
  Future<Map<int, Map<String, dynamic>>> _lookupGames(List<int> ids) async {
    final response = await http
        .get(Uri.parse('$_base/games?ids=${ids.join(',')}'))
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('CheapShark ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    final result = <int, Map<String, dynamic>>{};
    if (decoded is Map) {
      decoded.forEach((key, value) {
        final id = int.tryParse(key.toString());
        if (id != null && value is Map) {
          result[id] = Map<String, dynamic>.from(value);
        }
      });
    }
    return result;
  }

  /// Harga terkini untuk beberapa game sekaligus (dipakai Wishlist).
  Future<Map<int, StorePrice>> fetchCurrentPrices(List<int> gameIds) async {
    final ids = gameIds
        .where((id) => id > 0 && id < 100000000)
        .toSet()
        .toList();
    final result = <int, StorePrice>{};

    for (var i = 0; i < ids.length; i += 25) {
      final end = i + 25 > ids.length ? ids.length : i + 25;
      try {
        final map = await _lookupGames(ids.sublist(i, end));
        map.forEach((id, value) {
          final price = _pickDeal(value['deals']);
          if (price == null) return;
          double? everUsd;
          final ever = value['cheapestPriceEver'];
          if (ever is Map) {
            everUsd = double.tryParse(ever['price']?.toString() ?? '');
          }
          final info = value['info'];
          result[id] = StorePrice(
            priceUsd: price.priceUsd,
            discountPercent: price.discountPercent,
            cheapestEverUsd: everUsd,
            steamAppId: info is Map
                ? (info['steamAppID']?.toString() ?? '')
                : '',
          );
        });
      } catch (_) {
        // Abaikan chunk yang gagal.
      }
    }
    return result;
  }

  /// Pilih deal Steam (storeID 1); jika tidak ada, pakai harga termurah.
  StorePrice? _pickDeal(dynamic deals) {
    if (deals is! List || deals.isEmpty) return null;

    Map<String, dynamic>? best;
    for (final d in deals) {
      if (d is! Map) continue;
      final deal = Map<String, dynamic>.from(d);
      if (deal['storeID']?.toString() == '1') {
        best = deal;
        break;
      }
      final price = double.tryParse(deal['price']?.toString() ?? '');
      final bestPrice = best == null
          ? null
          : double.tryParse(best['price']?.toString() ?? '');
      if (price != null && (bestPrice == null || price < bestPrice)) {
        best = deal;
      }
    }
    if (best == null) return null;

    final price = double.tryParse(best['price']?.toString() ?? '');
    if (price == null) return null;
    final savings = double.tryParse(best['savings']?.toString() ?? '') ?? 0;
    return StorePrice(priceUsd: price, discountPercent: savings.round());
  }

  /// Cari game berdasarkan judul (dipakai tambah Wishlist manual).
  Future<List<GameSearchResult>> searchGames(String title) async {
    final uri = Uri.https('www.cheapshark.com', '/api/1.0/games', {
      'title': title,
      'limit': '10',
    });
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('CheapShark ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    final results = <GameSearchResult>[];
    if (decoded is List) {
      for (final item in decoded) {
        if (item is! Map) continue;
        final id = int.tryParse(item['gameID']?.toString() ?? '');
        if (id == null) continue;
        results.add(
          GameSearchResult(
            gameId: id,
            steamAppId: item['steamAppID']?.toString() ?? '',
            title: item['external']?.toString() ?? title,
            thumb: item['thumb']?.toString() ?? '',
            cheapestUsd:
                double.tryParse(item['cheapest']?.toString() ?? '') ?? 0,
          ),
        );
      }
    }
    return results;
  }
}
