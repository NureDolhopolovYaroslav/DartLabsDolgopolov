import 'package:store_inventory/store_inventory.dart';
import 'package:test/test.dart';

void main() {
  final referenceDate = DateTime(2026, 12, 26);

  group('Лабораторна робота 2: ООП-модель предметної області', () {
    setUp(Product.clearCache);

    test('Product.fromCsv розбирає коректний рядок і кидає FormatException на битий', () {
      final product = Product.fromCsv(
        'EL-0045;Клавіатура механічна;Електроніка;4;2850.00;2026-11-28',
      );
      expect(product.sku, equals('EL-0045'));
      expect(product.category, equals(ProductCategory.electronics));
      expect(product.totalValue, closeTo(11400.0, 0.001));
      expect(product.priceWithVat, closeTo(3420.0, 0.001));

      expect(
        () => Product.fromCsv('FD-0504;Цукор;Продукти;30;42.50;2026-02-30'),
        throwsFormatException,
      );
    });

    test('Product.cached повертає ідентичний екземпляр для однакового SKU', () {
      final a = Product.cached(
        sku: 'EL-0001',
        name: 'Товар A',
        category: ProductCategory.electronics,
        quantity: 5,
        price: 100.0,
        lastRestockedAt: DateTime(2026, 12, 1),
      );
      final b = Product.cached(
        sku: 'EL-0001',
        name: 'Інша назва',
        category: ProductCategory.electronics,
        quantity: 99,
        price: 999.0,
        lastRestockedAt: DateTime(2026, 12, 2),
      );
      expect(identical(a, b), isTrue);
      expect(Product.cacheSize, equals(1));
    });

    test(
      '== та hashCode коректно працюють у Set, а без hashCode Set має дублікат',
      () {
        final p1 = Product(
          sku: 'FD-0100',
          name: 'Кава',
          category: ProductCategory.groceries,
          quantity: 10,
          price: 500.0,
          lastRestockedAt: DateTime(2026, 12, 10),
        );
        final p2 = Product(
          sku: 'FD-0100',
          name: 'Кава',
          category: ProductCategory.groceries,
          quantity: 10,
          price: 500.0,
          lastRestockedAt: DateTime(2026, 12, 10),
        );
        expect(<Product>{p1, p2}.length, equals(1));

        final b1 = BrokenHashProduct('FD-0100', 'Кава');
        final b2 = BrokenHashProduct('FD-0100', 'Кава');
        expect(b1 == b2, isTrue);
        expect(<BrokenHashProduct>{b1, b2}.length, equals(2));
      },
    );

    test('sealed StockStatus і pattern matching з охоронцем when працюють коректно', () {
      final outOfStock = Product.zeroStock(
        sku: 'EL-0103',
        name: 'Павербанк',
        category: ProductCategory.electronics,
        price: 1690.0,
        lastRestockedAt: DateTime(2026, 9, 15),
      );
      expect(outOfStock.stockStatus, isA<OutOfStock>());
      expect(
        describeStockStatus(outOfStock.stockStatus),
        contains('Відсутній'),
      );
      expect(
        classifyRestockPriority(outOfStock, referenceDate: referenceDate),
        startsWith('КРИТИЧНИЙ'),
      );

      final expensiveLow = Product(
        sku: 'EL-0045',
        name: 'Клавіатура',
        category: ProductCategory.electronics,
        quantity: 4,
        price: 2850.0,
        lastRestockedAt: DateTime(2026, 12, 1),
      );
      expect(
        classifyRestockPriority(expensiveLow, referenceDate: referenceDate),
        startsWith('ТЕРМІНОВИЙ'),
      );
    });

    test('Repository<T extends Identifiable> та домішка Auditable працюють для різних класів', () {
      final repo = Repository<Product>()
        ..add(
          Product(
            sku: 'ST-0404',
            name: 'Папір A4',
            category: ProductCategory.stationery,
            quantity: 40,
            price: 265.0,
            lastRestockedAt: DateTime(2026, 12, 15),
          ),
        );
      final found = repo.findById('ST-0404');
      expect(found, isNotNull);
      expect(found?.buildAuditTag(), equals('[AUDIT:ST-0404] Папір A4'));

      final supplier = Supplier(
        code: 'SUP-01',
        companyName: 'ТОВ «Постач»',
        city: 'Харків',
      );
      expect(supplier.matchesQuery('постач'), isTrue);
      expect(supplier.buildAuditTag(), contains('SUP-01'));
    });
  });
}
