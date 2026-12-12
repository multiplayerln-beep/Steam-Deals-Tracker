import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class RegionInfo {
  final String locationLabel;
  final bool isIndonesia;
  final double exchangeRate;

  RegionInfo({
    required this.locationLabel,
    required this.isIndonesia,
    required this.exchangeRate,
  });
}

class LocationCurrencyService {
  final Geocoding _geocoding = Geocoding();

  Future<RegionInfo> detectRegion() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return RegionInfo(
          locationLabel: 'Global Store (GPS Off)',
          isIndonesia: false,
          exchangeRate: 1.0,
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return RegionInfo(
            locationLabel: 'Global Store (USD)',
            isIndonesia: false,
            exchangeRate: 1.0,
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return RegionInfo(
          locationLabel: 'Global Store (USD)',
          isIndonesia: false,
          exchangeRate: 1.0,
        );
      }

      Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 8),
        ),
      );

      List<Placemark> placemarks = await _geocoding
          .placemarkFromCoordinates(pos.latitude, pos.longitude)
          .timeout(const Duration(seconds: 8));

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final country = place.country ?? '';
        final city = place.subAdministrativeArea ?? place.locality ?? '';
        final isIndo =
            country.toLowerCase().contains('indonesia') ||
            place.isoCountryCode?.toUpperCase() == 'ID';

        return RegionInfo(
          locationLabel: isIndo
              ? '$city, Indonesia (IDR)'
              : '$city, $country (USD)',
          isIndonesia: isIndo,
          exchangeRate: isIndo ? 16000.0 : 1.0, // Kurs Rp16.000 per $1
        );
      }
    } catch (_) {}

    // Fallback default jika offline/gagal reverse geocoding
    return RegionInfo(
      locationLabel: 'Indonesia Region (IDR)',
      isIndonesia: true,
      exchangeRate: 16000.0,
    );
  }
}
