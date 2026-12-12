import 'package:flutter/material.dart';

import '../models/game.dart';
import '../services/cheapshark_service.dart';
import '../services/location_currency_service.dart';
import '../utils/price_format.dart';
import 'detail_screen.dart';

/// Menjelajahi seluruh game Steam dengan infinite scroll (dimuat per halaman).
class AllGamesScreen extends StatefulWidget {
  final RegionInfo? regionInfo;

  const AllGamesScreen({super.key, this.regionInfo});

  @override
  State<AllGamesScreen> createState() => _AllGamesScreenState();
}

class _AllGamesScreenState extends State<AllGamesScreen> {
  static const int _pageSize = 30;

  final CheapSharkService _api = CheapSharkService();
  final ScrollController _scroll = ScrollController();

  late final RegionInfo _region =
      widget.regionInfo ??
      RegionInfo(
        locationLabel: 'Indonesia (IDR)',
        isIndonesia: true,
        exchangeRate: 16000.0,
      );

  final List<Game> _games = [];
  final Set<int> _loadedIds = {}; // mencegah game dobel antar halaman

  int _nextPage = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  bool _onSaleOnly = false;

  // Setiap kali filter berubah, nomor sesi naik. Respons dari sesi lama
  // (yang datang terlambat) diabaikan supaya tidak mengacaukan daftar baru.
  int _session = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Muat halaman berikutnya saat hampir sampai di dasar daftar.
    if (_error == null &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    final session = _session;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final page = await _api.fetchDealsPage(
        page: _nextPage,
        pageSize: _pageSize,
        onSaleOnly: _onSaleOnly,
      );
      if (!mounted || session != _session) return;
      setState(() {
        for (final game in page) {
          if (_loadedIds.add(game.id)) _games.add(game);
        }
        _nextPage++;
        // Halaman yang tidak penuh berarti sudah halaman terakhir.
        _hasMore = page.length >= _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || session != _session) return;
      setState(() {
        _error = 'Gagal memuat game. Periksa koneksi internetmu.';
        _loading = false;
      });
    }
  }

  void _resetAndReload() {
    setState(() {
      _session++;
      _games.clear();
      _loadedIds.clear();
      _nextPage = 0;
      _hasMore = true;
      _loading = false;
      _error = null;
    });
    _loadMore();
  }

  Widget _buildFooter() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                setState(() => _error = null);
                _loadMore();
              },
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }
    if (!_hasMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: Text(
            'Sudah sampai akhir daftar 🎉',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Center(
        child: TextButton(
          onPressed: _loadMore,
          child: const Text('Muat lebih banyak'),
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_games.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_games.isEmpty && _error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _resetAndReload,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_games.isEmpty) {
      return const Center(child: Text('Tidak ada game.'));
    }

    return ListView.builder(
      controller: _scroll,
      itemCount: _games.length + 1, // +1 untuk footer (loading / akhir daftar)
      itemBuilder: (context, index) {
        if (index == _games.length) return _buildFooter();

        final game = _games[index];
        final priceText = formatGamePrice(game, _region);

        return ListTile(
          leading: Image.network(
            game.thumbnail,
            width: 80,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.videogame_asset),
          ),
          title: Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            game.discountPercent > 0
                ? 'Diskon ${game.discountPercent}% • $priceText'
                : priceText,
          ),
          trailing: game.isAllTimeLow
              ? const Icon(Icons.bolt, color: Colors.orange)
              : null,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  DetailScreen(game: game, regionInfo: _region),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Semua Game Steam')),
      body: Column(
        children: [
          SwitchListTile(
            title: const Text('Hanya yang sedang diskon'),
            value: _onSaleOnly,
            onChanged: (value) {
              _onSaleOnly = value;
              _resetAndReload();
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Menampilkan ${_games.length} game',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }
}
