import 'package:intl/intl.dart';

import '../models/game.dart';
import '../services/location_currency_service.dart';

/// Format harga sesuai region: Rupiah untuk Indonesia, Dollar untuk lainnya.
String formatPrice(int priceIdr, RegionInfo region) {
  if (region.isIndonesia) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(priceIdr);
  }
  return NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  ).format(priceIdr / 16000.0);
}

enum PriceKind { current, original, historicalLow }

/// Format harga sebuah game. Region Indonesia memakai harga rupiah (harga
/// resmi Steam Indonesia bila tersedia); region lain memakai harga USD asli
/// dari CheapShark, bukan hasil konversi balik dari rupiah.
String formatGamePrice(
  Game game,
  RegionInfo region, {
  PriceKind kind = PriceKind.current,
}) {
  final idr = switch (kind) {
    PriceKind.current => game.finalPrice,
    PriceKind.original => game.originalPrice,
    PriceKind.historicalLow => game.historicalLow,
  };
  if (region.isIndonesia) return formatPrice(idr, region);

  final usd = switch (kind) {
    PriceKind.current => game.usdFinal,
    PriceKind.original => game.usdOriginal,
    PriceKind.historicalLow => game.usdHistoricalLow,
  };
  if (usd > 0) {
    return NumberFormat.currency(
      locale: 'en_US',
      symbol: '\$',
      decimalDigits: 2,
    ).format(usd);
  }
  return formatPrice(idr, region);
}
