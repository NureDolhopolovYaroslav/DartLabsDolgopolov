import 'package:store_inventory/store_inventory.dart';
import 'package:test/test.dart';

void main() {
  final referenceDate = DateTime(2026, 12, 26);

  group('Лабораторна робота 1: розбір, валідація та агрегація', () {
    test('parseInventoryLine коректно розбирає валідний рядок', () {
      final outcome = parseInventoryLine(
        'EL-0012;Навушники бездротові;Електроніка;18;1499.50;2026-12-10',
      );
      expect(outcome.error, isNull);
      expect(outcome.product, isNotNull);
      expect(outcome.product?.sku, equals('EL-0012'));
      expect(outcome.product?.quantity, equals(18));
      expect(outcome.product?.price, closeTo(1499.50, 0.001));
    });

    test('parseInventoryLine відхиляє пошкоджені рядки без винятків', () {
      expect(
        parseInventoryLine('FD-0500;Без дати;Продукти;10;150.00').product,
        isNull,
      );
      expect(
        parseInventoryLine('EL-0501;Миша;Електроніка;багато;650.00;2026-12-01')
            .product,
        isNull,
      );
      expect(
        parseInventoryLine('FD-0504;Цукор;Продукти;30;42.50;2026-02-30')
            .product,
        isNull,
      );
    });

    test('maskSku маскує номер артикула через replaceAllMapped', () {
      expect(maskSku('EL-0045'), equals('EL-**45'));
      expect(maskSku('CHM-0318'), equals('CHM-**18'));
      expect(maskSku('INVALID'), equals('INVALID'));
    });

    test('validateProduct виявляє порушення діапазонів та формату', () {
      final invalid = (
        sku: 'BAD123',
        name: 'Тест',
        category: 'Канцтовари',
        quantity: -4,
        price: 0.0,
        lastRestockedAt: DateTime(2027, 3, 15),
      );
      final violations = validateProduct(invalid, referenceDate: referenceDate);
      expect(violations.length, equals(4));
    });

    test('замикання createProcessingCounter незалежно рахує записи', () {
      final counterA = createProcessingCounter();
      final counterB = createProcessingCounter();

      counterA.markAccepted();
      counterA.markAccepted();
      counterA.markRejected();
      counterB.markRejected();

      expect(counterA.snapshot(), equals((accepted: 2, rejected: 1, total: 3)));
      expect(counterB.snapshot(), equals((accepted: 0, rejected: 1, total: 1)));
    });
  });
}
