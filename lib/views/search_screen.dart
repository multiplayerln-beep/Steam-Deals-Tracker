import 'dart:async';

import 'package:flutter/material.dart';

import '../models/game.dart';
import '../services/cheapshark_service.dart';
import '../services/location_currency_service.dart';
import '../utils/price_format.dart';
import 'detail_screen.dart';

/// Pencarian game berdasarkan judul. Hasil muncul otomatis saat mengetik
/// (setelah jeda singkat), dimuat per halaman dengan infinite scroll.
class SearchScreen extends StatefulWidget {
  final RegionInfo? regionInfo;

  const SearchScreen({super.key, this.regionInfo});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const int _pageSize = 30;
  static const int _minChars = 2;

  final CheapSharkService _api = CheapSharkService();
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  late final RegionInfo _region =
      widget.regionInfo ??
      RegionInfo(
        locationLabel: 'Indonesia (IDR)',
        isIndonesia: true,
        exchangeRate: 16000.0,
      );

  final List<Game> _results = [];
  final Set<int> _loadedIds = {};

  String _query = '';
  int _nextPage = 0;
  bool _loading = false;
  bool _hasMore = false;
  bool _searched = false;
  bool _onSaleOnly = false;
  String? _error;

  // Naik setiap kali pencarian baru dimulai, sehingga jawaban lama yang
  // datang terlambat diabaikan.
  int _session = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_error == null &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    setState(() {}); // memperbarui tombol hapus (X)
    _debounce = Timer(
      const Duration(milliseconds: 450),
      () => _startSearch(value.trim()),
    );
  }

  void _startSearch(String query) {
    _session++;
    _results.clear();
    _loadedIds.clear();
    _nextPage = 0;
    _hasMore = false;
    _error = null;
    _loading = false;
    _query = query;

    if (query.length < _minChars) {
      setState(() => _searched = false);
      return;
    }
    setState(() => _searched = true);
    _loadMore();
  }

  // Judul yang sama persis / diawali kata yang diketik diurutkan lebih dulu.
  List<Game> _rank(List<Game> page, String query) {
    final q = query.toLowerCase();
    int score(Game g) {
      final title = g.title.toLowerCase();
      if (title == q) return 0;
      if (title.startsWith(q)) return 1;
      if (title.contains(' $q')) return 2;
      return 3;
    }

    final indexed = [for (var i = 0; i < page.length; i++) (i, page[i])];
    indexed.sort((a, b) {
      final c = score(a.$2).compareTo(score(b.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return [for (final item in indexed) item.$2];
  }

  Future<void> _loadMore() async {
    if (_loading || _query.length < _minChars) return;
    if (_nextPage > 0 && !_hasMore) return;

    final session = _session;
    final query = _query;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final page = await _api.fetchDealsPage(
        page: _nextPage,
        pageSize: _pageSize,
        onSaleOnly: _onSaleOnly,
        title: query,
      );
      if (!mounted || session != _session) return;
      setState(() {
        for (final game in _rank(page, query)) {
          if (_loadedIds.add(game.id)) _results.add(game);
        }
        _nextPage++;
        _hasMore = page.length >= _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || session != _session) return;
      setState(() {
        _error = 'Gagal mencari game. Periksa koneksi internetmu.';
        _loading = false;
      });
    }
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
            'Sudah sampai akhir hasil pencarian',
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

  Widget _buildMessage(IconData icon, String text, {Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_searched) {
      return _buildMessage(
        Icons.search,
        'Ketik minimal $_minChars huruf untuk mencari game di Steam.',
      );
    }
    if (_results.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty && _error != null) {
      return _buildMessage(
        Icons.wifi_off,
        _error!,
        action: ElevatedButton(
          onPressed: () => _startSearch(_query),
          child: const Text('Coba Lagi'),
        ),
      );
    }
    if (_results.isEmpty) {
      return _buildMessage(
        Icons.search_off,
        _onSaleOnly
            ? 'Tidak ada game diskon dengan judul "$_query". Coba matikan filter "Hanya yang diskon".'
            : 'Tidak ada game dengan judul "$_query".',
      );
    }

    return ListView.builder(
      controller: _scroll,
      itemCount: _results.length + 1, // +1 untuk footer
      itemBuilder: (context, index) {
        if (index == _results.length) return _buildFooter();

        final game = _results[index];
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
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (value) {
            _debounce?.cancel();
            _startSearch(value.trim());
          },
          decoration: InputDecoration(
            hintText: 'Cari game di Steam...',
            border: InputBorder.none,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Hapus',
                    onPressed: () {
                      _controller.clear();
                      _debounce?.cancel();
                      _startSearch('');
                    },
                  ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Hanya yang diskon'),
                  selected: _onSaleOnly,
                  onSelected: (value) {
                    setState(() => _onSaleOnly = value);
                    _startSearch(_query);
                  },
                ),
                const SizedBox(width: 12),
                if (_searched && _results.isNotEmpty)
                  Expanded(
                    child: Text(
                      '${_results.length} hasil',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }
}
