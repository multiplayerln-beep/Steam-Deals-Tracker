import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/game.dart';
import 'cheapshark_service.dart';
import 'steam_store_service.dart';

class WishlistItem {
  final int gameId;
  final String title;
  final String thumbnail;
  final int currentPriceIdr;
  final int targetPriceIdr;
  final int discountPercent;
  final String note;

  WishlistItem({
    required this.gameId,
    required this.title,
    required this.thumbnail,
    required this.currentPriceIdr,
    required this.targetPriceIdr,
    required this.discountPercent,
    required this.note,
  });

  Map<String, dynamic> toJson() => {
    'gameId': gameId,
    'title': title,
    'thumbnail': thumbnail,
    'currentPriceIdr': currentPriceIdr,
    'targetPriceIdr': targetPriceIdr,
    'discountPercent': discountPercent,
    'note': note,
  };

  factory WishlistItem.fromJson(Map<String, dynamic> json) => WishlistItem(
    gameId: json['gameId'],
    title: json['title'],
    thumbnail: json['thumbnail'],
    currentPriceIdr: json['currentPriceIdr'],
    targetPriceIdr: json['targetPriceIdr'],
    discountPercent: json['discountPercent'] ?? 0,
    note: json['note'] ?? '',
  );
}

class WishlistService {
  static const String _storageKey = 'steam_wishlist_items';

  // READ
  Future<List<WishlistItem>> getWishlist() async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_storageKey) ?? [];
    return rawList
        .map((item) => WishlistItem.fromJson(jsonDecode(item)))
        .toList();
  }

  // CREATE — mengembalikan false jika game sudah ada di wishlist
  Future<bool> addToWishlist(
    Game game, {
    int? targetPriceIdr,
    String note = 'Pantau diskon',
  }) async {
    final list = await getWishlist();
    if (list.any((item) => item.gameId == game.id)) return false;

    list.add(
      WishlistItem(
        gameId: game.id,
        title: game.title,
        thumbnail: game.thumbnail,
        currentPriceIdr: game.finalPrice,
        targetPriceIdr: targetPriceIdr ?? _defaultTarget(game),
        discountPercent: game.discountPercent,
        note: note,
      ),
    );
    await _saveList(list);
    return true;
  }

  // Target bawaan: harga termurah sepanjang masa, atau 10% lebih murah dari
  // harga sekarang. (Dulu target = harga sekarang, sehingga alert langsung aktif.)
  int _defaultTarget(Game game) {
    if (game.historicalLow > 0 && game.historicalLow < game.finalPrice) {
      return game.historicalLow;
    }
    return (game.finalPrice * 0.9).round();
  }

  // REFRESH — ambil harga terbaru dari CheapShark untuk semua item
  Future<List<WishlistItem>> refreshPrices() async {
    final list = await getWishlist();
    if (list.isEmpty) return list;
    try {
      final prices = await CheapSharkService().fetchCurrentPrices(
        list.map((i) => i.gameId).toList(),
      );
      if (prices.isEmpty) return list;

      // Harga resmi Steam Indonesia (rupiah) untuk game yang punya appid Steam
      final steamPrices = await SteamStoreService().fetchIdrPrices(
        prices.values.map((p) => p.steamAppId).toList(),
      );

      var changed = false;
      final updated = list.map((item) {
        final p = prices[item.gameId];
        if (p == null) return item;
        final sp = steamPrices[p.steamAppId];
        final newPrice = sp != null
            ? sp.finalIdr
            : (p.priceUsd * kUsdToIdr).round();
        final newDiscount = sp != null ? sp.discountPercent : p.discountPercent;
        if (newPrice == item.currentPriceIdr &&
            newDiscount == item.discountPercent) {
          return item;
        }
        changed = true;
        return WishlistItem(
          gameId: item.gameId,
          title: item.title,
          thumbnail: item.thumbnail,
          currentPriceIdr: newPrice,
          targetPriceIdr: item.targetPriceIdr,
          discountPercent: newDiscount,
          note: item.note,
        );
      }).toList();

      if (changed) await _saveList(updated);
      return updated;
    } catch (_) {
      return list;
    }
  }

  // UPDATE
  Future<void> updateWishlistItem(
    int gameId,
    int newTargetPriceIdr,
    String newNote,
  ) async {
    final list = await getWishlist();
    final index = list.indexWhere((item) => item.gameId == gameId);
    if (index != -1) {
      final old = list[index];
      list[index] = WishlistItem(
        gameId: old.gameId,
        title: old.title,
        thumbnail: old.thumbnail,
        currentPriceIdr: old.currentPriceIdr,
        targetPriceIdr: newTargetPriceIdr,
        discountPercent: old.discountPercent,
        note: newNote,
      );
      await _saveList(list);
    }
  }

  // DELETE
  Future<void> removeFromWishlist(int gameId) async {
    final list = await getWishlist();
    list.removeWhere((item) => item.gameId == gameId);
    await _saveList(list);
  }

  Future<void> _saveList(List<WishlistItem> list) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = list.map((item) => jsonEncode(item.toJson())).toList();
    await prefs.setStringList(_storageKey, encoded);
  }
}
