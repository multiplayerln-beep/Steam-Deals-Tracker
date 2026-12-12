import 'dart:convert';

import 'package:http/http.dart' as http;

/// Detail game dari Steam Store API (spesifikasi, genre, platform, dll).
class SteamDetails {
  final String headerImage;
  final String shortDescription;
  final List<String> genres;
  final String sysReq;
  final List<String> platforms;

  SteamDetails({
    required this.headerImage,
    required this.shortDescription,
    required this.genres,
    required this.sysReq,
    required this.platforms,
  });
}

/// Harga resmi sebuah game di Steam Indonesia (dalam rupiah).
class SteamPrice {
  final int initialIdr;
  final int finalIdr;
  final int discountPercent;

  SteamPrice({
    required this.initialIdr,
    required this.finalIdr,
    required this.discountPercent,
  });
}

class SteamStoreService {
  static final Map<String, SteamDetails?> _cache = {};

  Future<SteamDetails?> fetchDetails(String appId) async {
    if (appId.isEmpty || appId == '0') return null;
    if (_cache.containsKey(appId)) return _cache[appId];

    try {
      final uri = Uri.https('store.steampowered.com', '/api/appdetails', {
        'appids': appId,
        'l': 'english',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null; // jangan di-cache

      final decoded = jsonDecode(response.body);
      final entry = decoded is Map ? decoded[appId] : null;
      if (entry is! Map || entry['success'] != true || entry['data'] is! Map) {
        _cache[appId] = null;
        return null;
      }

      final data = Map<String, dynamic>.from(entry['data'] as Map);

      final genres = <String>[];
      final rawGenres = data['genres'];
      if (rawGenres is List) {
        for (final g in rawGenres) {
          if (g is Map && g['description'] != null) {
            genres.add(g['description'].toString());
          }
        }
      }

      final platforms = <String>[];
      final rawPlatforms = data['platforms'];
      if (rawPlatforms is Map) {
        if (rawPlatforms['windows'] == true) platforms.add('Windows');
        if (rawPlatforms['mac'] == true) platforms.add('macOS');
        if (rawPlatforms['linux'] == true) {
          platforms.add('Linux');
          platforms.add('SteamOS'); // SteamOS berbasis Linux
        }
      }

      final details = SteamDetails(
        headerImage: data['header_image']?.toString() ?? '',
        shortDescription: _stripHtml(
          data['short_description']?.toString() ?? '',
        ),
        genres: genres,
        sysReq: _buildSysReq(data['pc_requirements']),
        platforms: platforms,
      );
      _cache[appId] = details;
      return details;
    } catch (_) {
      return null; // gagal jaringan / timeout: boleh dicoba lagi nanti
    }
  }

  /// Harga resmi di Steam Indonesia (cc=id) untuk banyak game sekaligus.
  /// Steam hanya mengizinkan banyak appid per permintaan jika memakai
  /// filters=price_overview. Hasil: peta appId -> harga (game tanpa harga
  /// atau gagal diambil tidak dimasukkan; fungsi ini tidak melempar error).
  Future<Map<String, SteamPrice>> fetchIdrPrices(List<String> appIds) async {
    final ids = appIds
        .where((id) => id.isNotEmpty && id != '0')
        .toSet()
        .toList();
    final chunks = <List<String>>[];
    for (var i = 0; i < ids.length; i += 25) {
      final end = i + 25 > ids.length ? ids.length : i + 25;
      chunks.add(ids.sublist(i, end));
    }
    final results = await Future.wait(chunks.map(_fetchPriceChunk));
    final all = <String, SteamPrice>{};
    for (final map in results) {
      all.addAll(map);
    }
    return all;
  }

  Future<Map<String, SteamPrice>> _fetchPriceChunk(List<String> ids) async {
    final out = <String, SteamPrice>{};
    try {
      // Koma pada daftar appid ditulis apa adanya (bukan %2C).
      final uri = Uri.parse(
        'https://store.steampowered.com/api/appdetails'
        '?appids=${ids.join(',')}&filters=price_overview&cc=id',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return out;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return out;

      decoded.forEach((key, entry) {
        if (entry is! Map || entry['success'] != true) return;
        final data = entry['data'];
        if (data is! Map) return; // game gratis / tanpa harga: data = []
        final po = data['price_overview'];
        if (po is! Map || po['currency']?.toString() != 'IDR') return;

        final finalIdr = _toIdr(po['final'], po['final_formatted']);
        if (finalIdr <= 0) return;
        final discount = (po['discount_percent'] as num?)?.toInt() ?? 0;
        final initialIdr = discount > 0
            ? _toIdr(po['initial'], po['initial_formatted'])
            : finalIdr;

        out[key.toString()] = SteamPrice(
          initialIdr: initialIdr > 0 ? initialIdr : finalIdr,
          finalIdr: finalIdr,
          discountPercent: discount,
        );
      });
    } catch (_) {
      // Gagal jaringan / timeout: pemanggil memakai harga perkiraan.
    }
    return out;
  }

  // Angka rupiah diambil dari teks yang ditampilkan Steam (mis. "Rp 101 140"),
  // yaitu harga persis seperti di toko. Cadangan: nilai `final` / 100.
  int _toIdr(dynamic minorUnits, dynamic formatted) {
    final digits = (formatted?.toString() ?? '').replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    final parsed = int.tryParse(digits);
    if (parsed != null && parsed > 0) return parsed;
    final minor = minorUnits is num
        ? minorUnits
        : num.tryParse(minorUnits?.toString() ?? '');
    return minor == null ? 0 : (minor / 100).round();
  }

  // Steam mengirim `[]` (bukan Map) jika game tidak punya data spesifikasi.
  String _buildSysReq(dynamic pc) {
    if (pc is! Map) return '';
    final min = _stripHtml(pc['minimum']?.toString() ?? '');
    final rec = _stripHtml(pc['recommended']?.toString() ?? '');
    return [min, rec].where((s) => s.isNotEmpty).join('\n\n');
  }

  String _stripHtml(String html) {
    var s = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</li>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&');
    s = s
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .join('\n');
    return s;
  }
}
