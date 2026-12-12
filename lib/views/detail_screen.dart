import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/game.dart';
import '../services/location_currency_service.dart';
import '../services/steam_store_service.dart';
import '../services/wishlist_service.dart';
import '../utils/price_format.dart';

class DetailScreen extends StatefulWidget {
  final Game game;
  final RegionInfo regionInfo;

  DetailScreen({super.key, required this.game, RegionInfo? regionInfo})
    : regionInfo =
          regionInfo ??
          RegionInfo(
            locationLabel: 'Indonesia (IDR)',
            isIndonesia: true,
            exchangeRate: 16000.0,
          );

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final SteamStoreService _steamService = SteamStoreService();
  final WishlistService _wishlistService = WishlistService();

  SteamDetails? _details;
  bool _loadingDetails = true;
  WishlistItem? _wishItem;

  Game get game => widget.game;

  // Harga termurah sepanjang masa hanya perkiraan jika harga rupiah memakai
  // harga Steam Indonesia (dihitung dari rasio terhadap harga dollar).
  bool get _atlApprox => game.priceIsSteam && widget.regionInfo.isIndonesia;

  @override
  void initState() {
    super.initState();
    _loadDetails();
    _loadWishlistState();
  }

  Future<void> _loadDetails() async {
    final details = await _steamService.fetchDetails(game.steamAppId);
    if (!mounted) return;
    setState(() {
      _details = details;
      _loadingDetails = false;
    });
  }

  Future<void> _loadWishlistState() async {
    final list = await _wishlistService.getWishlist();
    if (!mounted) return;
    final matches = list.where((w) => w.gameId == game.id);
    setState(() => _wishItem = matches.isEmpty ? null : matches.first);
  }

  String _formatPrice(int priceIdr) => formatPrice(priceIdr, widget.regionInfo);

  int get _suggestedTarget {
    if (game.historicalLow > 0 && game.historicalLow < game.finalPrice) {
      return game.historicalLow;
    }
    return (game.finalPrice * 0.9).round();
  }

  Future<void> _setWishlistAlert() async {
    final existing = _wishItem;
    final controller = TextEditingController(
      text: (existing?.targetPriceIdr ?? _suggestedTarget).toString(),
    );

    final target = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          existing == null ? 'Set Wishlist Alert' : 'Ubah Target Harga',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Harga sekarang: ${formatGamePrice(game, widget.regionInfo)}'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target Harga (IDR)',
                helperText: 'Kamu dapat alert saat harga ≤ target',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (target == null || !mounted) return;

    if (existing == null) {
      await _wishlistService.addToWishlist(
        game,
        targetPriceIdr: target,
        note: 'Alert dari halaman detail',
      );
    } else {
      await _wishlistService.updateWishlistItem(game.id, target, existing.note);
    }
    await _loadWishlistState();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          existing == null
              ? '🔥 ${game.title} ditambahkan ke Wishlist! Alert di ${_formatPrice(target)}.'
              : 'Target ${game.title} diperbarui ke ${_formatPrice(target)}.',
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;

    final headerUrl = (details != null && details.headerImage.isNotEmpty)
        ? details.headerImage
        : game.thumbnail;

    final genreText = (details != null && details.genres.isNotEmpty)
        ? details.genres.join(', ')
        : (game.genre.isNotEmpty && game.genre != '-'
              ? game.genre
              : (_loadingDetails ? 'Memuat...' : '-'));

    final sysReqText = (details != null && details.sysReq.isNotEmpty)
        ? details.sysReq
        : (game.sysReq.isNotEmpty && game.sysReq != '-' ? game.sysReq : '');

    return Scaffold(
      appBar: AppBar(title: Text(game.title)),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.network(
              headerUrl,
              key: ValueKey(headerUrl),
              width: double.infinity,
              height: 220,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(
                height: 220,
                child: Center(child: Icon(Icons.videogame_asset, size: 48)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    game.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Genre: $genreText',
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                  if (game.ratingText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      game.ratingText,
                      style: const TextStyle(color: Colors.lightBlueAccent),
                    ),
                  ],
                  if (details != null && details.platforms.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: details.platforms
                          .where((p) => p != 'SteamOS')
                          .map((p) => Chip(label: Text(p)))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: const Color(0xFF4C6B22),
                          child: Text(
                            '-${game.discountPercent}%',
                            style: const TextStyle(
                              color: Color(0xFFA4D007),
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatGamePrice(
                                game,
                                widget.regionInfo,
                                kind: PriceKind.original,
                              ),
                              style: const TextStyle(
                                color: Colors.grey,
                                decoration: TextDecoration.lineThrough,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              formatGamePrice(game, widget.regionInfo),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.regionInfo.isIndonesia
                        ? (game.priceIsSteam
                              ? 'Harga resmi Steam Indonesia'
                              : 'Perkiraan harga (kurs tetap Rp 16.000 per USD)')
                        : 'Harga Steam dalam USD',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  if (game.historicalLow > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          game.isAllTimeLow ? Icons.bolt : Icons.history,
                          size: 20,
                          color: game.isAllTimeLow
                              ? Colors.orange
                              : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            game.isAllTimeLow
                                ? 'Harga terendah sepanjang masa!'
                                : 'Termurah sepanjang masa${_atlApprox ? ' (perkiraan)' : ''}: ${formatGamePrice(game, widget.regionInfo, kind: PriceKind.historicalLow)}',
                            style: TextStyle(
                              color: game.isAllTimeLow
                                  ? Colors.orange
                                  : Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.local_offer,
                        color: Colors.grey,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          game.endsIn,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    ],
                  ),
                  if (game.lastChange != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.update, color: Colors.grey, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Harga diperbarui: ${DateFormat('d MMM yyyy, HH:mm').format(game.lastChange!)}',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                  if (details != null &&
                      details.shortDescription.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Tentang Game',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      details.shortDescription,
                      style: const TextStyle(fontSize: 15, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 24),
                  const Text(
                    'System Requirements',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (_loadingDetails)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    Text(
                      sysReqText.isNotEmpty
                          ? sysReqText
                          : 'Data spesifikasi tidak tersedia.',
                      style: const TextStyle(fontSize: 15, height: 1.5),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ElevatedButton.icon(
          onPressed: _setWishlistAlert,
          icon: const Icon(Icons.notifications_active, color: Colors.white),
          label: Text(
            _wishItem == null ? 'Set Wishlist Alert' : 'Ubah Target Alert',
            style: const TextStyle(
              fontSize: 16,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blueAccent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}
