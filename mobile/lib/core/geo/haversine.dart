import 'dart:math' as math;

/// Вычисляет расстояние в метрах между двумя точками по формуле Haversine.
double distanceMeters(double aLat, double aLng, double bLat, double bLng) {
  const double earthRadiusMeters = 6371000.0;
  double toRad(double deg) => deg * math.pi / 180.0;

  final dLat = toRad(bLat - aLat);
  final dLng = toRad(bLng - aLng);
  final sinLat = math.sin(dLat / 2);
  final sinLng = math.sin(dLng / 2);
  final h = sinLat * sinLat +
      math.cos(toRad(aLat)) * math.cos(toRad(bLat)) * sinLng * sinLng;
  return 2 * earthRadiusMeters * math.asin(math.sqrt(h));
}
