import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';

/// Canonical Saudi city list for Registration & Profile pickers.
/// Falls back to [City.bundledSaudiCities] when offline or on transient errors
/// so the user is never blocked from picking their city.
final citiesProvider = FutureProvider<List<City>>(
  (ref) async {
    try {
      final fetched = await ref.read(mobileContentServiceProvider).cities();
      return fetched.isNotEmpty ? fetched : City.bundledSaudiCities;
    } catch (_) {
      return City.bundledSaudiCities;
    }
  },
  retry: (_, __) => null,
);
