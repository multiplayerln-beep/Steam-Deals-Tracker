import 'package:flutter/material.dart';

import '../models/game.dart';
import '../services/cheapshark_service.dart';
import '../services/location_currency_service.dart';
import '../services/wishlist_service.dart';
import '../utils/price_format.dart';
import 'all_games_screen.dart';
import 'detail_screen.dart';
import 'filter_screen.dart';
import 'notification_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'widgets/preference_block.dart';
import 'wishlist_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final CheapSharkService _apiService = CheapSharkService();
  final LocationCurrencyService _locationService = LocationCurrencyService();
  final WishlistService _wishlistService = WishlistService();

  int _selectedIndex = 0;
  late Future<List<Game>> _gamesFuture;
  List<Game> _cachedGames = [];
  List<WishlistItem> _wishlistItems = [];

  // Muat lebih banyak promo
  static const int _pageSize = 30;
  final Set<int> _loadedIds = {};
  int _nextDealsPage = 1; // halaman 0 sudah dimuat bersama daftar awal
  bool _hasMoreDeals = true;
  bool _loadingMore = false;
  String? _moreError;
  int _dealsSession = 0; // naik tiap refresh; hasil lama diabaikan

  RegionInfo _regionInfo = RegionInfo(
    locationLabel: 'Mendeteksi lokasi GPS...',
    isIndonesia: true,
    exchangeRate: 16000.0,
  );

  @override
  void initState() {
    super.initState();
    _gamesFuture = _loadAllData();
  }

  Future<List<Game>> _loadAllData({bool forceRefresh = false}) async {
    // Jalankan paralel supaya data game tidak menunggu GPS
    final regionFuture = _locationService.detectRegion();
    final wishlistFuture = _wishlistService.refreshPrices();
    final gamesFuture = _apiService.fetchSteamDeals(forceRefresh: forceRefresh);

    final region = await regionFuture;
    final wishlist = await wishlistFuture;
    final games = await gamesFuture;

    if (mounted) {
      setState(() {
        _regionInfo = region;
        _wishlistItems = wishlist;
        _cachedGames = List<Game>.of(games);
        _loadedIds
          ..clear()
          ..addAll(games.map((g) => g.id));
        _dealsSession++;
        _nextDealsPage = 1;
        _hasMoreDeals = games.length >= _pageSize;
        _loadingMore = false;
        _moreError = null;
      });
    }
    return games;
  }

  // Muat halaman promo berikutnya. [wantNewAtl] > 0: lanjut memuat (maks. 3
  // halaman) sampai ada setidaknya sebanyak itu game All-Time Low baru.
  Future<void> _loadMoreDeals({int wantNewAtl = 0}) async {
    if (_loadingMore || !_hasMoreDeals) return;
    final session = _dealsSession;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });

    var newAtl = 0;
    var pages = 0;
    try {
      do {
        final page = await _apiService.fetchDealsPage(
          page: _nextDealsPage,
          pageSize: _pageSize,
          onSaleOnly: true,
        );
        if (!mounted || session != _dealsSession) return;
        final added = <Game>[];
        for (final game in page) {
          if (_loadedIds.add(game.id)) added.add(game);
        }
        newAtl += added.where((g) => g.isAllTimeLow).length;
        pages++;
        setState(() {
          _cachedGames.addAll(added);
          _nextDealsPage++;
          _hasMoreDeals = page.length >= _pageSize;
        });
      } while (wantNewAtl > 0 &&
          newAtl < wantNewAtl &&
          _hasMoreDeals &&
          pages < 3);
    } catch (_) {
      if (!mounted || session != _dealsSession) return;
      setState(() {
        _moreError = 'Gagal memuat game tambahan. Periksa koneksi internetmu.';
      });
    }
    if (mounted && session == _dealsSession) {
      setState(() => _loadingMore = false);
    }
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ProfileScreen()),
    );
  }

  void _openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchScreen(regionInfo: _regionInfo),
      ),
    );
  }

  void _openAllGames() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AllGamesScreen(regionInfo: _regionInfo),
      ),
    );
  }

  Future<void> _onRefresh() async {
    final future = _loadAllData(forceRefresh: true);
    setState(() => _gamesFuture = future);
    await future.catchError((_) => <Game>[]);
  }

  Future<void> _refreshWishlist() async {
    final wishlist = await _wishlistService.getWishlist();
    if (mounted) {
      setState(() {
        _wishlistItems = wishlist;
      });
    }
  }

  // Toggle simulasi region saat presentasi jika GPS emulator belum diset
  void _toggleCurrencyRegion() {
    setState(() {
      if (_regionInfo.isIndonesia) {
        _regionInfo = RegionInfo(
          locationLabel: 'United States Store (USD)',
          isIndonesia: false,
          exchangeRate: 1.0,
        );
      } else {
        _regionInfo = RegionInfo(
          locationLabel: 'Malang, Indonesia (IDR)',
          isIndonesia: true,
          exchangeRate: 16000.0,
        );
      }
    });
  }

  Future<void> _toggleWishlistGame(Game game) async {
    final exists = _wishlistItems.any((w) => w.gameId == game.id);
    if (exists) {
      await _wishlistService.removeFromWishlist(game.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${game.title} dihapus dari Wishlist')),
      );
    } else {
      await _wishlistService.addToWishlist(game);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${game.title} ditambahkan ke Wishlist!'),
          backgroundColor: Colors.green,
        ),
      );
    }
    _refreshWishlist();
  }

  @override
  Widget build(BuildContext context) {
    final int alertCount =
        _wishlistItems.length +
        _cachedGames.where((g) => g.isAllTimeLow).take(3).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Steam Deals Live',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          // Ikon Lonceng Notifikasi + Badge Angka
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications),
                tooltip: 'Notifikasi Diskon',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => NotificationScreen(
                        wishlistItems: _wishlistItems,
                        allDeals: _cachedGames,
                        regionInfo: _regionInfo,
                      ),
                    ),
                  );
                },
              ),
              if (alertCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$alertCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner Lokasi GPS & Sinkronisasi Mata Uang
          InkWell(
            onTap: _toggleCurrencyRegion,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFF1B2838),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on,
                    color: Colors.lightBlueAccent,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Region: ${_regionInfo.locationLabel}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const Text(
                    'Ganti Kurs',
                    style: TextStyle(
                      color: Color(0xFFA4D007),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Kolom pencarian (membuka layar pencarian)
          InkWell(
            onTap: _openSearch,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.search, color: Colors.grey),
                  SizedBox(width: 8),
                  Text(
                    'Cari game di Steam...',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Game>>(
              future: _gamesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                } else if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "Gagal memuat API: ${snapshot.error}",
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () => setState(
                              () => _gamesFuture = _loadAllData(
                                forceRefresh: true,
                              ),
                            ),
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  );
                } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Center(child: Text("Tidak ada data promo."));
                }

                List<Game> allGames = _cachedGames;
                List<Game> allTimeLowGames = allGames
                    .where((g) => g.isAllTimeLow)
                    .toList();

                return RefreshIndicator(
                  onRefresh: _onRefresh,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Text(
                            "🔥 All-Time Low Deals (Live API)",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (allTimeLowGames.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Belum ada game di harga terendah sepanjang masa saat ini.',
                                  style: TextStyle(color: Colors.grey),
                                ),
                                if (_hasMoreDeals)
                                  TextButton(
                                    onPressed: _loadingMore
                                        ? null
                                        : () => _loadMoreDeals(wantNewAtl: 3),
                                    child: Text(
                                      _loadingMore
                                          ? 'Memuat...'
                                          : 'Cari lebih banyak',
                                    ),
                                  ),
                              ],
                            ),
                          )
                        else
                          SizedBox(
                            height: 225,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount:
                                  allTimeLowGames.length +
                                  (_hasMoreDeals ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == allTimeLowGames.length) {
                                  return _buildMoreCard();
                                }
                                return _buildGameCard(allTimeLowGames[index]);
                              },
                            ),
                          ),
                        // Rekomendasi sesuai preference (tepat di bawah All-Time Low)
                        PreferenceBlock(
                          games: _cachedGames,
                          cardBuilder: _buildGameCard,
                          hasMore: _hasMoreDeals,
                          loadingMore: _loadingMore,
                          onLoadMore: () => _loadMoreDeals(),
                          onOpenProfile: _openProfile,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                "Semua Promo Steam",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextButton(
                                onPressed: _openAllGames,
                                child: const Text('Lihat Semua'),
                              ),
                            ],
                          ),
                        ),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: allGames.length,
                          itemBuilder: (context, index) {
                            final game = allGames[index];
                            final isWishlisted = _wishlistItems.any(
                              (w) => w.gameId == game.id,
                            );

                            return ListTile(
                              leading: Image.network(
                                game.thumbnail,
                                width: 80,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.videogame_asset),
                              ),
                              title: Text(
                                game.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                "Diskon ${game.discountPercent}% • ${formatGamePrice(game, _regionInfo)}",
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  isWishlisted
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  color: isWishlisted
                                      ? Colors.red
                                      : Colors.grey,
                                ),
                                onPressed: () => _toggleWishlistGame(game),
                              ),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => DetailScreen(
                                      game: game,
                                      regionInfo: _regionInfo,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: _buildMoreFooter(),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _openAllGames,
                              icon: const Icon(Icons.apps),
                              label: const Text('Jelajahi Semua Game Steam'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        backgroundColor: const Color(0xFF171D25),
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FilterScreen(regionInfo: _regionInfo),
              ),
            ).then((_) {
              setState(() => _selectedIndex = 0);
            });
          } else if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => WishlistScreen(regionInfo: _regionInfo),
              ),
            ).then((_) {
              _refreshWishlist();
              setState(() => _selectedIndex = 0);
            });
          } else if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const ProfileScreen()),
            ).then((_) {
              setState(() => _selectedIndex = 0);
            });
          }
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Beranda"),
          BottomNavigationBarItem(
            icon: Icon(Icons.filter_alt),
            label: "Deep Filter",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.favorite),
            label: "Wishlist",
          ),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profil"),
        ],
      ),
    );
  }

  // Kartu "Lihat lebih banyak" di ujung daftar All-Time Low
  Widget _buildMoreCard() {
    return GestureDetector(
      onTap: _loadingMore ? null : () => _loadMoreDeals(wantNewAtl: 3),
      child: Container(
        width: 130,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: _loadingMore
              ? const CircularProgressIndicator()
              : const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_circle_outline, size: 32),
                    SizedBox(height: 8),
                    Text('Lihat lebih banyak', textAlign: TextAlign.center),
                  ],
                ),
        ),
      ),
    );
  }

  // Bagian bawah daftar "Semua Promo Steam"
  Widget _buildMoreFooter() {
    if (_loadingMore) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (_moreError != null) {
      return Column(
        children: [
          Text(_moreError!, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _loadMoreDeals(),
            child: const Text('Coba Lagi'),
          ),
        ],
      );
    }
    if (!_hasMoreDeals) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Text(
            'Semua promo sudah ditampilkan 🎉',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _loadMoreDeals(),
        icon: const Icon(Icons.expand_more),
        label: Text('Muat Lebih Banyak (${_cachedGames.length} dimuat)'),
      ),
    );
  }

  Widget _buildGameCard(Game game) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) =>
                DetailScreen(game: game, regionInfo: _regionInfo),
          ),
        );
      },
      child: Container(
        width: 165,
        margin: const EdgeInsets.only(left: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              child: Image.network(
                game.thumbnail,
                height: 90,
                width: 165,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 90,
                  child: Center(child: Icon(Icons.videogame_asset)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    game.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        color: const Color(0xFF4C6B22),
                        child: Text(
                          "-${game.discountPercent}%",
                          style: const TextStyle(
                            color: Color(0xFFA4D007),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          formatGamePrice(game, _regionInfo),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
