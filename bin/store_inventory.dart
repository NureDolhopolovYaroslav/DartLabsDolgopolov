import 'package:store_inventory/store_inventory.dart';

/// Фіксована опорна дата для відтворюваної демонстрації ЛР 2.
final DateTime demoReferenceDate = DateTime(2026, 12, 26);

/// Точка входу консольного застосунку лабораторної роботи 2.
void main() {
  final productRepo = Repository<Product>();
  final parseErrors = <String>[];

  for (final line in sampleCsvLines) {
    try {
      productRepo.add(Product.fromCsv(line));
    } on FormatException catch (e) {
      parseErrors.add('${e.message} -> ${e.source}');
    } on ArgumentError catch (e) {
      parseErrors.add('Помилка валідації: ${e.message}');
    }
  }

  print('=== ЛАБОРАТОРНА РОБОТА 2: ООП-МОДЕЛЬ СКЛАДУ ===');
  print('Завантажено в Repository<Product>: ${productRepo.length} позицій');
  print('Відхилено пошкоджених рядків: ${parseErrors.length}');
  for (final err in parseErrors) {
    print('  [ERR] $err');
  }
  print('');

  // 1. Деструктуризація запису (record) з кількома метриками
  final (:skuCount, :totalUnits, :totalValue, :averagePrice) =
      calculateInventoryMetrics(productRepo.all);
  print('--- Зведені метрики (деструктуризація record) ---');
  print('Позицій: $skuCount | Одиниць: $totalUnits');
  print(
    'Загальна вартість: ${totalValue.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel | '
    'Середня ціна: ${averagePrice.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
  );
  print('');

  // 2. Фабричний конструктор із кешуванням та іменований конструктор zeroStock
  Product.clearCache();
  final cachedFirst = Product.cached(
    sku: 'EL-0777',
    name: 'Монітор 27"',
    category: ProductCategory.electronics,
    quantity: 6,
    price: 8900.0,
    lastRestockedAt: DateTime(2026, 12, 1),
  );
  final cachedSecond = Product.cached(
    sku: 'EL-0777',
    name: 'Інша назва (ігнорується через кеш)',
    category: ProductCategory.electronics,
    quantity: 1,
    price: 100.0,
    lastRestockedAt: DateTime(2026, 12, 2),
  );
  final zeroItem = Product.zeroStock(
    sku: 'ST-0888',
    name: 'Степлер металевий',
    category: ProductCategory.stationery,
    price: 180.0,
    lastRestockedAt: DateTime(2026, 11, 10),
  );
  print('--- Фабричний кеш та іменований конструктор ---');
  print(
    'identical(cachedFirst, cachedSecond) = '
    '${identical(cachedFirst, cachedSecond)} (cacheSize=${Product.cacheSize})',
  );
  print(
    'zeroStock: $zeroItem (ціна з ПДВ: ${zeroItem.priceWithVat.toStringAsFixed(2)} $currencyLabel)',
  );
  print('');

  // 3. Експеримент із == та hashCode у Set
  final p1 = Product(
    sku: 'FD-0900',
    name: 'Шоколад чорний',
    category: ProductCategory.groceries,
    quantity: 10,
    price: 85.0,
    lastRestockedAt: DateTime(2026, 12, 20),
  );
  final p2 = Product(
    sku: 'FD-0900',
    name: 'Шоколад чорний',
    category: ProductCategory.groceries,
    quantity: 10,
    price: 85.0,
    lastRestockedAt: DateTime(2026, 12, 20),
  );
  final validSet = <Product>{p1, p2};

  final brokenA = BrokenHashProduct('FD-0900', 'Шоколад чорний');
  final brokenB = BrokenHashProduct('FD-0900', 'Шоколад чорний');
  final brokenSet = <BrokenHashProduct>{brokenA, brokenB};

  print('--- Експеримент == та hashCode у Set ---');
  print('Product: p1 == p2 -> ${p1 == p2}, розмір Set: ${validSet.length}');
  print(
    'BrokenHashProduct (без hashCode): a == b -> ${brokenA == brokenB}, '
    'розмір Set: ${brokenSet.length}',
  );
  print('');

  // 4. Запечатана ієрархія StockStatus + switch без default + pattern з when
  print('--- Стани залишків (sealed switch) та пріоритети (when) ---');
  for (final item in productRepo.all.take(6)) {
    final status = item.stockStatus;
    print('  * ${item.sku.maskedSku} ${item.name}:');
    print('      Стан: ${describeStockStatus(status)}');
    print('      Дія:  ${status.recommendAction()}');
    print(
      '      Пріоритет: '
      '${classifyRestockPriority(item, referenceDate: demoReferenceDate)}',
    );
  }
  print('');

  // 5. Домішка Auditable у двох різних класах (Product і Supplier)
  final supplierRepo = Repository<Supplier>()
    ..add(
      Supplier(
        code: 'SUP-01',
        companyName: 'ТОВ «ТехноПостач»',
        city: 'Харків',
      ),
    );
  print('--- Домішка Auditable для різних гілок ієрархії ---');
  final sampleProduct = productRepo.findById('EL-0045');
  final sampleSupplier = supplierRepo.findById('SUP-01');
  if (sampleProduct != null) {
    print('  Товар:        ${sampleProduct.buildAuditTag()}');
  }
  if (sampleSupplier != null) {
    print('  Постачальник: ${sampleSupplier.buildAuditTag()}');
  }
}
