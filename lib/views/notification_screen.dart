import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/game.dart';
import '../services/location_currency_service.dart';
import '../services/wishlist_service.dart';
import '../utils/price_format.dart';

class NotificationScreen extends StatelessWidget {
  final List<WishlistItem> wishlistItems;
  final List<Game> allDeals;
  final RegionInfo regionInfo;

  const NotificationScreen({
    super.key,
    required this.wishlistItems,
    required this.allDeals,
    required this.regionInfo,
  });

  String _formatPrice(int priceIdr) {
    if (regionInfo.isIndonesia) {
      return NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: 0,
      ).format(priceIdr);
    } else {
      return NumberFormat.currency(
        locale: 'en_US',
        symbol: '\$',
        decimalDigits: 2,
      ).format(priceIdr / 16000.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Cek game di wishlist yang harganya <= target atau sedang diskon
    final wishlistAlerts = wishlistItems.where((w) {
      return w.currentPriceIdr <= w.targetPriceIdr || w.discountPercent >= 50;
    }).toList();

    // Ambil 5 promo All-Time Low teratas dari API sebagai notifikasi global
    final topDeals = allDeals.where((g) => g.isAllTimeLow).take(5).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi Price Alert')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '🔔 Peringatan Wishlist Kamu',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (wishlistAlerts.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Belum ada game di Wishlist yang mencapai target diskon. Tambahkan game ke Wishlist untuk memantau harga!',
                ),
              ),
            )
          else
            ...wishlistAlerts.map(
              (item) => Card(
                color: const Color(0xFF1E2A38),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Colors.green,
                    child: Icon(Icons.local_offer, color: Colors.white),
                  ),
                  title: Text(
                    'Price Drop: ${item.title}!',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'Sedang diskon ${item.discountPercent}% menjadi ${_formatPrice(item.currentPriceIdr)} (Target: ${_formatPrice(item.targetPriceIdr)})',
                  ),
                ),
              ),
            ),
          const SizedBox(height: 20),
          const Text(
            '🔥 Rekomendasi All-Time Low Hari Ini',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (topDeals.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Belum ada promo di harga terendah sepanjang masa saat ini.',
                ),
              ),
            ),
          ...topDeals.map(
            (game) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Colors.orange,
                  child: Icon(Icons.bolt, color: Colors.white),
                ),
                title: Text(
                  game.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Rekor termurah! Diskon -${game.discountPercent}% (${formatGamePrice(game, regionInfo)})',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
