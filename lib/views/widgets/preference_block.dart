import 'package:flutter/material.dart';

import '../../models/game.dart';
import '../../models/game_preference.dart';
import '../../services/recommendation_service.dart';
import '../../state/session_controller.dart';

/// Blok "Rekomendasi Untukmu": game diskon yang cocok dengan kategori
/// preferensi pengguna. Ditempatkan tepat di bawah All-Time Low Deals.
///
/// Urutan kondisi tampilan:
///  1. Belum ada kategori dipilih  -> empty state + tombol "Atur Preference"
///  2. Sedang memindai, belum ada hasil -> indikator progres
///  3. Ada hasil                   -> daftar kartu (+ "Cari lebih banyak")
///  4. Pemindaian selesai, kosong  -> pesan + tombol, plus fallback berupa
///                                    diskon terbesar saat ini
class PreferenceBlock extends StatefulWidget {
  final List<Game> games;
  final Widget Function(Game game) cardBuilder;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;
  final VoidCallback onOpenProfile;

  const PreferenceBlock({
    super.key,
    required this.games,
    required this.cardBuilder,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
    required this.onOpenProfile,
  });

  @override
  State<PreferenceBlock> createState() => _PreferenceBlockState();
}

class _PreferenceBlockState extends State<PreferenceBlock> {
  static const int _batchSize = 5;
  static const int _maxCards = 10;

  final SessionController _session = SessionController.instance;
  final RecommendationService _service = RecommendationService();

  List<RecommendedGame> _matches = [];
  bool _scanning = false;
  int _scanned = 0;
  int _scanSession = 0; // naik tiap pemindaian baru; yang lama dihentikan
  String _signature = '';
  List<Game>? _knownList;
  int _knownLength = 0;

  @override
  void initState() {
    super.initState();
    _signature = _session.preferenceSignature;
    _session.addListener(_onSessionChanged);
    _scanFrom(0, notify: false);
  }

  @override
  void didUpdateWidget(covariant PreferenceBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final games = widget.games;
    if (!identical(games, _knownList) || games.length < _knownLength) {
      _scanFrom(0, notify: false); // daftar diganti (mis. refresh)
    } else if (games.length > _knownLength) {
      _scanFrom(_knownLength, notify: false); // hanya game yang baru dimuat
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _scanSession++; // hentikan pemindaian yang masih berjalan
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final signature = _session.preferenceSignature;
    if (signature == _signature) return;
    _signature = signature; // akun atau pilihan kategori berubah
    _scanFrom(0);
  }

  int _compare(RecommendedGame a, RecommendedGame b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.order.compareTo(b.order);
  }

  /// Memindai game mulai indeks [start]; [start] = 0 berarti dari awal.
  Future<void> _scanFrom(int start, {bool notify = true}) async {
    final session = ++_scanSession;
    final games = widget.games;
    final preference = _session.preference;
    _knownList = games;
    _knownLength = games.length;

    if (start == 0) _matches = [];
    _scanned = start;

    if (preference.isEmpty || games.length <= start) {
      _scanning = false;
      if (notify && mounted) setState(() {});
      return;
    }

    _scanning = true;
    if (notify && mounted) setState(() {});

    for (var i = start; i < games.length; i += _batchSize) {
      final end = i + _batchSize > games.length ? games.length : i + _batchSize;
      final found = await _service.evaluate(
        games.sublist(i, end),
        preference,
        startIndex: i,
      );
      if (!mounted || session != _scanSession) return;
      setState(() {
        _matches = [..._matches, ...found]..sort(_compare);
        _scanned = end;
      });
    }

    if (mounted && session == _scanSession) {
      setState(() => _scanning = false);
    }
  }

  // ---------- Tampilan ----------
  @override
  Widget build(BuildContext context) {
    final preference = _session.preference;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(preference),
          if (preference.isEmpty)
            _buildEmptyPreferences()
          else if (_matches.isEmpty && _scanning)
            _buildScanning()
          else if (_matches.isEmpty)
            _buildNoMatch()
          else
            _buildMatches(),
        ],
      ),
    );
  }

  Widget _buildHeader(GamePreference preference) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Rekomendasi Untukmu',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: 'Atur preference',
                icon: const Icon(Icons.tune),
                onPressed: widget.onOpenProfile,
              ),
            ],
          ),
          if (!preference.isEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final label in preference.selected)
                  Chip(
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: EdgeInsets.zero,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }

  Widget _buildEmptyPreferences() {
    return _panel(
      child: Column(
        children: [
          const Icon(Icons.interests_outlined, size: 40, color: Colors.grey),
          const SizedBox(height: 8),
          const Text(
            'Belum ada kategori favorit',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pilih kategori game (Action, RPG, Indie, dll.) di Profil untuk '
            'melihat rekomendasi diskon di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: widget.onOpenProfile,
            icon: const Icon(Icons.tune),
            label: const Text('Atur Preference'),
          ),
        ],
      ),
    );
  }

  Widget _buildScanning() {
    return _panel(
      child: Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Mencari game sesuai preferensimu... '
              '($_scanned/${widget.games.length})',
              style: const TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoMatch() {
    final fallback =
        (List<Game>.of(widget.games)
              ..sort((a, b) => b.discountPercent.compareTo(a.discountPercent)))
            .take(5)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Belum ada game diskon yang cocok dengan kategorimu di '
                '${widget.games.length} game yang dimuat.',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (widget.hasMore)
                    OutlinedButton(
                      onPressed: widget.loadingMore ? null : widget.onLoadMore,
                      child: Text(
                        widget.loadingMore ? 'Memuat...' : 'Cari lebih banyak',
                      ),
                    ),
                  TextButton(
                    onPressed: widget.onOpenProfile,
                    child: const Text('Ubah preference'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (fallback.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Sementara, ini diskon terbesar saat ini:',
              style: TextStyle(color: Colors.grey),
            ),
          ),
          _cardList(fallback, withMore: false),
        ],
      ],
    );
  }

  Widget _buildMatches() {
    final shown = _matches.take(_maxCards).map((m) => m.game).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardList(shown, withMore: true),
        if (_scanning)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Masih memindai game lain... ($_scanned/${widget.games.length})',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _cardList(List<Game> games, {required bool withMore}) {
    final showMore = withMore && widget.hasMore;
    return SizedBox(
      height: 225,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: games.length + (showMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == games.length) return _buildMoreCard();
          return widget.cardBuilder(games[index]);
        },
      ),
    );
  }

  Widget _buildMoreCard() {
    return GestureDetector(
      onTap: widget.loadingMore ? null : widget.onLoadMore,
      child: Container(
        width: 130,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: widget.loadingMore
              ? const CircularProgressIndicator()
              : const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_circle_outline, size: 32),
                    SizedBox(height: 8),
                    Text('Cari lebih banyak', textAlign: TextAlign.center),
                  ],
                ),
        ),
      ),
    );
  }
}
