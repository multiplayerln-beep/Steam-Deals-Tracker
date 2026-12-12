import 'package:flutter/material.dart';

import '../models/game.dart';
import '../services/cheapshark_service.dart';
import '../services/data_service.dart';
import '../services/location_currency_service.dart';
import '../services/steam_store_service.dart';
import 'detail_screen.dart';

class FilterScreen extends StatefulWidget {
  final RegionInfo? regionInfo;

  const FilterScreen({super.key, this.regionInfo});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  static const int _pageSize = 30;

  final CheapSharkService _apiService = CheapSharkService();
  final SteamStoreService _steamService = SteamStoreService();
  final DataService _offlineService = DataService();

  List<Game> _games = [];
  final Set<int> _loadedIds = {};
  bool _loading = true;
  bool _offline = false;
  String? _error;

  // Muat lebih banyak game
  int _nextPage = 1; // halaman 0 sudah dimuat bersama daftar awal
  bool _hasMore = true;
  bool _loadingMore = false;
  String? _moreError;

  // Antrian pengambilan OS & spesifikasi dari Steam
  final List<int> _detailQueue = [];
  bool _detailsRunning = false;
  int _detailsTotal = 0;
  int _detailsLoaded = 0;

  // Naik setiap daftar dimuat ulang; pekerjaan lama dihentikan.
  int _session = 0;

  double _minDiscount = 0;
  String _sysReqSearch = "";
  final List<String> _selectedOS = [];

  final List<String> _availableOS = ["Windows", "macOS", "Linux", "SteamOS"];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    _session++;
    _detailQueue.clear();
    _detailsRunning = false;
    _detailsTotal = 0;
    _detailsLoaded = 0;
    setState(() {
      _loading = true;
      _error = null;
      _offline = false;
      _loadingMore = false;
      _moreError = null;
    });

    try {
      final games = await _apiService.fetchSteamDeals(
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _games = List<Game>.of(games);
        _loadedIds
          ..clear()
          ..addAll(_games.map((g) => g.id));
        _nextPage = 1;
        _hasMore = games.length >= _pageSize;
        _loading = false;
      });
      _enqueueDetails(0);
    } catch (apiError) {
      // API gagal: pakai data lokal (assets/data/games.json) sebagai cadangan.
      try {
        final local = await _offlineService.loadGames();
        if (!mounted) return;
        setState(() {
          _games = local;
          _offline = true;
          _hasMore = false;
          _loading = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _error = apiError.toString();
          _loading = false;
        });
      }
    }
  }

  // Muat halaman promo berikutnya dan tambahkan ke daftar.
  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _offline) return;
    final session = _session;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });

    try {
      final page = await _apiService.fetchDealsPage(
        page: _nextPage,
        pageSize: _pageSize,
        onSaleOnly: true,
      );
      if (!mounted || session != _session) return;
      final start = _games.length;
      setState(() {
        for (final game in page) {
          if (_loadedIds.add(game.id)) _games.add(game);
        }
        _nextPage++;
        _hasMore = page.length >= _pageSize;
        _loadingMore = false;
      });
      _enqueueDetails(start);
    } catch (_) {
      if (!mounted || session != _session) return;
      setState(() {
        _moreError = 'Gagal memuat game tambahan. Periksa koneksi internetmu.';
        _loadingMore = false;
      });
    }
  }

  // Tambahkan game [from..akhir] ke antrian pengambilan detail Steam.
  void _enqueueDetails(int from) {
    if (_offline) return;
    for (var i = from; i < _games.length; i++) {
      _detailQueue.add(i);
    }
    _detailsTotal += _games.length - from;
    _runDetailWorker();
  }

  // Ambil OS & spesifikasi asli dari Steam Store API, 5 game sekaligus.
  Future<void> _runDetailWorker() async {
    if (_detailsRunning) return;
    _detailsRunning = true;
    if (mounted) setState(() {});
    final session = _session;

    while (_detailQueue.isNotEmpty) {
      final take = _detailQueue.length < 5 ? _detailQueue.length : 5;
      final batch = _detailQueue.sublist(0, take);
      _detailQueue.removeRange(0, take);

      final results = await Future.wait(
        batch.map((k) => _steamService.fetchDetails(_games[k].steamAppId)),
      );
      if (!mounted || session != _session) return;
      setState(() {
        for (var n = 0; n < batch.length; n++) {
          final details = results[n];
          final k = batch[n];
          if (details != null) {
            _games[k] = _games[k].copyWith(
              genre: details.genres.join(', '),
              sysReq: details.sysReq,
              os: details.platforms,
            );
          }
          _detailsLoaded++;
        }
      });
    }

    _detailsRunning = false;
    if (mounted) setState(() {});
  }

  List<Game> _applyFilters() {
    return _games.where((game) {
      // A. Cek Diskon
      final matchDiscount = game.discountPercent >= _minDiscount;

      // B. Cek Spek dengan Word Boundary
      var matchSys = true;
      if (_sysReqSearch.trim().isNotEmpty) {
        final query = RegExp.escape(_sysReqSearch.trim().toLowerCase());
        final regex = RegExp(r'\b' + query, caseSensitive: false);
        matchSys = regex.hasMatch(game.sysReq.toLowerCase());
      }

      // C. Cek OS (logika AND jika memilih lebih dari 1 OS)
      var matchOs = true;
      if (_selectedOS.isNotEmpty) {
        matchOs = _selectedOS.every((selected) {
          return game.os.any(
            (gameOs) => gameOs.toLowerCase() == selected.toLowerCase(),
          );
        });
      }

      return matchDiscount && matchSys && matchOs;
    }).toList();
  }

  // Bagian bawah daftar: info jumlah + tombol muat lebih banyak
  Widget _buildLoadMoreArea(int shownCount) {
    final Widget action;
    if (_offline) {
      action = const SizedBox.shrink();
    } else if (_loadingMore) {
      action = const Padding(
        padding: EdgeInsets.all(8),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_moreError != null) {
      action = Column(
        children: [
          Text(_moreError!, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _loadMore, child: const Text('Coba Lagi')),
        ],
      );
    } else if (_hasMore) {
      action = SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _loadMore,
          icon: const Icon(Icons.expand_more),
          label: const Text('Muat Lebih Banyak Game'),
        ),
      );
    } else {
      action = const Center(
        child: Text(
          'Semua promo sudah dimuat 🎉',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            'Menampilkan $shownCount dari ${_games.length} game yang dimuat',
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 8),
          action,
        ],
      ),
    );
  }

  Widget _buildResults() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Gagal memuat data: $_error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _load(forceRefresh: true),
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_games.isEmpty) {
      return const Center(child: Text("Tidak ada data."));
    }

    final filteredGames = _applyFilters();
    final needsDetails =
        _sysReqSearch.trim().isNotEmpty || _selectedOS.isNotEmpty;

    if (filteredGames.isEmpty) {
      return SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: Text(
                _detailsRunning && needsDetails
                    ? "Masih memuat data spesifikasi & OS dari Steam..."
                    : "Tidak ada game yang cocok dengan filter.",
                textAlign: TextAlign.center,
              ),
            ),
            _buildLoadMoreArea(0),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: filteredGames.length + 1, // +1 untuk area muat lebih banyak
      itemBuilder: (context, index) {
        if (index == filteredGames.length) {
          return _buildLoadMoreArea(filteredGames.length);
        }

        final game = filteredGames[index];
        final osText = game.os.isEmpty
            ? '-'
            : game.os.where((o) => o != 'SteamOS').join(', ');
        final specText = game.sysReq.isEmpty || game.sysReq == '-'
            ? '-'
            : game.sysReq.replaceAll('\n', ' ');

        return Card(
          child: ListTile(
            leading: Image.network(
              game.thumbnail,
              width: 80,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(Icons.videogame_asset),
            ),
            title: Text(game.title),
            subtitle: Text(
              "OS: $osText\nSpek: $specText",
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              "-${game.discountPercent}%",
              style: const TextStyle(
                color: Color(0xFFA4D007),
                fontWeight: FontWeight.bold,
              ),
            ),
            isThreeLine: true,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    DetailScreen(game: game, regionInfo: widget.regionInfo),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deep Filter Pencarian'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang dari API',
            onPressed: _loading ? null : () => _load(forceRefresh: true),
          ),
        ],
      ),
      body: Column(
        children: [
          // PANEL FILTER
          Container(
            padding: const EdgeInsets.all(16),
            color: Theme.of(context).cardColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Filter Diskon (Slider)
                Text(
                  "Minimal Diskon: ${_minDiscount.toInt()}%",
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Slider(
                  value: _minDiscount,
                  min: 0,
                  max: 90,
                  divisions: 9,
                  label: "${_minDiscount.toInt()}%",
                  activeColor: const Color.fromARGB(255, 41, 145, 248),
                  onChanged: (value) {
                    setState(() {
                      _minDiscount = value;
                    });
                  },
                ),

                // 2. Filter Spesifikasi (TextField)
                const Text(
                  "Cari Spesifikasi (Misal: 16 GB, GTX):",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: InputDecoration(
                    hintText: "Ketik spesifikasi...",
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onChanged: (value) {
                    setState(() {
                      _sysReqSearch = value;
                    });
                  },
                ),
                const SizedBox(height: 16),

                // 3. Filter OS (FilterChip)
                const Text(
                  "Kompatibilitas OS:",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Wrap(
                  spacing: 8,
                  children: _availableOS.map((os) {
                    final isSelected = _selectedOS.contains(os);
                    return FilterChip(
                      label: Text(os),
                      selected: isSelected,
                      selectedColor: Colors.blueAccent.withValues(alpha: 0.5),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _selectedOS.add(os);
                          } else {
                            _selectedOS.remove(os);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          if (_offline)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.orange.withValues(alpha: 0.2),
              child: const Text(
                'Mode offline: API tidak terjangkau, memakai data contoh lokal.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          if (_detailsRunning)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: _detailsTotal == 0
                      ? null
                      : _detailsLoaded / _detailsTotal,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Text(
                    'Memuat OS & spesifikasi dari Steam ($_detailsLoaded/$_detailsTotal)...',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),

          // HASIL FILTER
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }
}
