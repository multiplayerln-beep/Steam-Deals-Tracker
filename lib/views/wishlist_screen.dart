import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/game.dart';
import '../services/cheapshark_service.dart';
import '../services/location_currency_service.dart';
import '../services/steam_store_service.dart';
import '../services/wishlist_service.dart';

class WishlistScreen extends StatefulWidget {
  final RegionInfo regionInfo;

  const WishlistScreen({super.key, required this.regionInfo});

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  final WishlistService _wishlistService = WishlistService();
  final CheapSharkService _apiService = CheapSharkService();
  List<WishlistItem> _items = [];
  bool _isLoading = true;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _loadWishlist().then((_) => _refreshPrices());
  }

  Future<void> _loadWishlist() async {
    final data = await _wishlistService.getWishlist();
    if (!mounted) return;
    setState(() {
      _items = data;
      _isLoading = false;
    });
  }

  // Ambil harga terbaru dari CheapShark untuk semua game di wishlist
  Future<void> _refreshPrices() async {
    if (_isRefreshing || _items.isEmpty) return;
    setState(() => _isRefreshing = true);
    final data = await _wishlistService.refreshPrices();
    if (!mounted) return;
    setState(() {
      _items = data;
      _isRefreshing = false;
    });
  }

  // Cari game asli di CheapShark berdasarkan judul (null jika tidak ketemu)
  Future<Game?> _resolveGame(String title) async {
    try {
      final results = await _apiService.searchGames(title);
      if (results.isEmpty) return null;

      final lower = title.toLowerCase();
      final match = results.firstWhere(
        (r) => r.title.toLowerCase() == lower,
        orElse: () => results.first,
      );

      final prices = await _apiService.fetchCurrentPrices([match.gameId]);
      final price = prices[match.gameId];
      final currentUsd = price?.priceUsd ?? match.cheapestUsd;
      final discount = price?.discountPercent ?? 0;
      final everUsd = price?.cheapestEverUsd;

      // Perkiraan dari kurs tetap (dipakai jika harga Steam tidak tersedia)
      var current = (currentUsd * kUsdToIdr).round();
      var original = current;
      var low = everUsd == null ? 0 : (everUsd * kUsdToIdr).round();
      final atlFlag = everUsd == null ? null : low >= current;
      var discountPercent = discount;
      var fromSteam = false;

      // Harga resmi Steam Indonesia (rupiah), bila tersedia
      final steam = (await SteamStoreService().fetchIdrPrices([
        match.steamAppId,
      ]))[match.steamAppId];
      if (steam != null) {
        if (low > 0 && current > 0) {
          low = (low * steam.finalIdr / current).round();
        }
        current = steam.finalIdr;
        original = steam.initialIdr;
        discountPercent = steam.discountPercent;
        fromSteam = true;
      }

      return Game(
        id: match.gameId,
        title: match.title,
        originalPrice: original,
        discountPercent: discountPercent,
        finalPrice: current,
        historicalLow: low,
        endsIn: 'Pantauan Manual',
        thumbnail: match.thumb,
        genre: 'Wishlist',
        sysReq: '-',
        os: const [],
        steamAppId: match.steamAppId,
        usdFinal: currentUsd,
        usdOriginal: (discount > 0 && discount < 100)
            ? currentUsd / (1 - discount / 100)
            : currentUsd,
        usdHistoricalLow: everUsd ?? 0,
        priceIsSteam: fromSteam,
        atlFlag: atlFlag,
      );
    } catch (_) {
      return null;
    }
  }

  String _formatPrice(int priceIdr) {
    if (widget.regionInfo.isIndonesia) {
      return NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: 0,
      ).format(priceIdr);
    } else {
      final usd = priceIdr / 16000.0;
      return NumberFormat.currency(
        locale: 'en_US',
        symbol: '\$',
        decimalDigits: 2,
      ).format(usd);
    }
  }

  // CREATE MANUAL DIALOG
  void _showAddManualDialog() {
    final titleController = TextEditingController();
    final targetController = TextEditingController(text: '100000');
    final noteController = TextEditingController(text: 'Tunggu Steam Sale');
    var busy = false;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tambah Wishlist Manual'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(labelText: 'Judul Game'),
            ),
            TextField(
              controller: targetController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target Harga (IDR)',
              ),
            ),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(labelText: 'Catatan'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final title = titleController.text.trim();
              final target =
                  int.tryParse(targetController.text.trim()) ?? 100000;
              if (title.isEmpty || busy) return;
              busy = true;
              final game = await _resolveGame(title);
              busy = false;
              if (!context.mounted) return;
              if (game == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Game "$title" tidak ditemukan di CheapShark. Cek ejaan judulnya.',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              final added = await _wishlistService.addToWishlist(
                game,
                targetPriceIdr: target,
                note: noteController.text.trim(),
              );
              if (!context.mounted) return;
              Navigator.pop(context);
              _loadWishlist();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    added
                        ? '${game.title} ditambahkan ke Wishlist!'
                        : '${game.title} sudah ada di Wishlist.',
                  ),
                  backgroundColor: added ? Colors.green : Colors.orange,
                ),
              );
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  // UPDATE DIALOG
  void _showEditDialog(WishlistItem item) {
    final targetController = TextEditingController(
      text: item.targetPriceIdr.toString(),
    );
    final noteController = TextEditingController(text: item.note);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit Target: ${item.title}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: targetController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target Harga Baru (IDR)',
              ),
            ),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(labelText: 'Catatan Pantauan'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newTarget =
                  int.tryParse(targetController.text.trim()) ??
                  item.targetPriceIdr;
              await _wishlistService.updateWishlistItem(
                item.gameId,
                newTarget,
                noteController.text.trim(),
              );
              if (!context.mounted) return;
              Navigator.pop(context);
              _loadWishlist();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Target Wishlist diperbarui!'),
                  backgroundColor: Colors.blue,
                ),
              );
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // DELETE CONFIRMATION DIALOG
  void _confirmDelete(WishlistItem item) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus dari Wishlist?'),
        content: Text('Yakin ingin menghapus "${item.title}" dari pantauan?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _wishlistService.removeFromWishlist(item.gameId);
              if (!context.mounted) return;
              Navigator.pop(context);
              _loadWishlist();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Dihapus dari Wishlist'),
                  backgroundColor: Colors.red,
                ),
              );
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wishlist & Target Harga'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Perbarui harga',
            onPressed: _isRefreshing ? null : _refreshPrices,
          ),
        ],
        bottom: _isRefreshing
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Wishlist masih kosong.\nTekan ikon ❤️ pada daftar game di Beranda atau tombol + di bawah.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                final isDealReached =
                    item.currentPriceIdr <= item.targetPriceIdr;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        item.thumbnail,
                        width: 70,
                        height: 45,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.videogame_asset),
                      ),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Harga Saat Ini: ${_formatPrice(item.currentPriceIdr)} (-${item.discountPercent}%)',
                        ),
                        Text(
                          'Target Kamu: ${_formatPrice(item.targetPriceIdr)}',
                          style: TextStyle(
                            color: isDealReached
                                ? Colors.greenAccent
                                : Colors.orangeAccent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (item.note.isNotEmpty)
                          Text(
                            'Catatan: ${item.note}',
                            style: const TextStyle(fontSize: 12),
                          ),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') _showEditDialog(item);
                        if (value == 'delete') _confirmDelete(item);
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text('Edit Target'),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('Hapus')),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddManualDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
