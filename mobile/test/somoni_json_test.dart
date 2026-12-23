import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/money/somoni_json.dart';
import 'package:liniya_mobile/data/repositories/api_mappers.dart';

void main() {
  group('somoniToDirams', () {
    test('число сомони с дробной частью', () {
      expect(somoniToDirams(900), 90000);
      expect(somoniToDirams(297.5), 29750);
      expect(somoniToDirams(0.01), 1);
      expect(somoniToDirams(1234567.89), 123456789);
      expect(somoniToDirams(19.99), 1999);
      expect(somoniToDirams(-52.5), -5250);
    });
    test('строка разбирается текстом', () {
      expect(somoniToDirams('52.50'), 5250);
      expect(somoniToDirams('52'), 5200);
      expect(somoniToDirams('0.5'), 50);
      expect(somoniToDirams('1234567.89'), 123456789);
    });
    test('null даёт 0, мусор бросает FormatException', () {
      expect(somoniToDirams(null), 0);
      expect(() => somoniToDirams('abc'), throwsFormatException);
      expect(() => somoniToDirams('1.234'), throwsFormatException);
      expect(() => somoniToDirams(true), throwsFormatException);
    });
  });

  group('diramsToSomoniJson', () {
    test('значения и обратимость', () {
      expect(diramsToSomoniJson(29750), 297.5);
      expect(diramsToSomoniJson(90000), 900);
      expect(diramsToSomoniJson(90000), isA<int>());
      expect(diramsToSomoniJson(1), 0.01);
      expect(diramsToSomoniJson(-5), -0.05);
      for (final d in [0, 1, 7, 99, 100, 29750, 123456789, 99999999999999]) {
        expect(somoniToDirams(diramsToSomoniJson(d)), d);
      }
    });
  });

  test('маппер: начисление с outstanding 297.5 даёт долг 29750 дирамов', () {
    final dash = mapStudentDashboard(
      points: const {}, schedule: const {},
      charges: const [
        {'outstanding': 297.5},
        {'outstanding': 100},
      ],
    );
    expect(dash.monthlyDebtDirams, 39750);
    final inv = mapCharge(
      {'id': 1, 'period': '2026-12', 'outstanding': 297.5, 'total': 400.25},
      childId: 1,
      childName: 'A',
    );
    expect(inv.amountDirams, 29750);
    final paid = mapCharge(
      {'id': 2, 'period': '2026-12', 'outstanding': 0, 'total': 400.25},
      childId: 1,
      childName: 'A',
    );
    expect(paid.amountDirams, 40025);
  });
}
