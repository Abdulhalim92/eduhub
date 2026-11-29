import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/geo/haversine.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/state/app_state.dart';

void main() {
  group('Dirams.format (BR-027)', () {
    test('форматирует целые сомони и дирамы без float', () {
      expect(Dirams.format(0), '0 с.');
      expect(Dirams.format(6000), '60 с.');
      expect(Dirams.format(125050), '1 250,50 с.');
      expect(Dirams.format(-505), '-5,05 с.');
    });
  });

  group('Haversine geo-check-in (LRN-TCH-010)', () {
    test('точка рядом с филиалом попадает в радиус 100 м, дальняя отклоняется',
        () {
      const branchLat = 38.5762;
      const branchLng = 68.7864;

      final nearDist = distanceMeters(branchLat + 0.0002, branchLng, branchLat, branchLng);
      expect(nearDist, lessThanOrEqualTo(kShiftRadiusMeters));

      final farDist = distanceMeters(branchLat + 0.004, branchLng, branchLat, branchLng);
      expect(farDist, greaterThan(kShiftRadiusMeters));
    });
  });

  testWidgets('экран входа рендерится и переключает язык RU/TJ',
      (tester) async {
    final state = AppState();
    await tester.pumpWidget(LiniyaApp(appState: state));

    expect(find.text('Вход в «Линию»'), findsOneWidget);
    await tester.tap(find.text('RU'));
    await tester.pumpAndSettle();
    expect(find.text('Воридшавӣ ба «Линия»'), findsOneWidget);
  });
}
