import 'package:store_inventory/store_inventory.dart';

/// Мінімальна вартість позиції для демонстрації фабрики предикатів.
const double highValueElectronicsThreshold = 5000.0;

/// Артикул для демонстрації безпечного пошуку наявного товару.
const String sampleExistingSku = 'EL-0045';

/// Артикул для демонстрації безпечного пошуку відсутнього товару.
const String sampleMissingSku = 'ZZ-9999';

/// Кількість найсвіжіших постачань для демонстрації зворотного сортування.
const int recentRestocksPreviewCount = 3;

/// Фіксована опорна дата для відтворюваного запуску демонстрації.
final DateTime demoReferenceDate = DateTime(2026, 12, 26);

/// Точка входу консольного застосунку лабораторної роботи 1.
void main() {
  final counter = createProcessingCounter();
  final validProducts = <ProductRecord>[];
  final parseErrors = <String>[];
  final validationErrors = <String>[];

  for (final line in rawInventoryLines) {
    final outcome = parseInventoryLine(line);
    final product = outcome.product;

    if (product == null) {
      counter.markRejected();
      parseErrors.add(outcome.error ?? 'Невідома помилка розбору');
      continue;
    }

    final violations = validateProduct(
      product,
      referenceDate: demoReferenceDate,
    );
    if (violations.isNotEmpty) {
      counter.markRejected();
      validationErrors.add('${product.sku}: ${violations.join('; ')}');
      continue;
    }

    counter.markAccepted();
    validProducts.add(product);
  }

  final stats = counter.snapshot();
  print('Оброблено вхідних рядків: ${stats.total}');
  print('Прийнято валідних записів: ${stats.accepted}');
  print('Відхилено записів: ${stats.rejected}');
  print('');

  print('--- Помилки розбору (${parseErrors.length}) ---');
  for (final error in parseErrors) {
    print('  [PARSE] $error');
  }
  print('');

  print('--- Порушення валідації (${validationErrors.length}) ---');
  for (final error in validationErrors) {
    print('  [VALID] $error');
  }
  print('');

  final report = buildInventoryReport(
    validProducts,
    referenceDate: demoReferenceDate,
  );
  print(report);

  final electronicsFilter = createCategoryValuePredicate(
    category: electronicsCategory,
    minTotalValue: highValueElectronicsThreshold,
  );
  final highValueElectronics = validProducts.where(electronicsFilter).toList();
  print(
    '--- Фільтр-замикання: "$electronicsCategory" з вартістю >= '
    '${highValueElectronicsThreshold.toStringAsFixed(currencyDecimalPlaces)} '
    '$currencyLabel ---',
  );
  for (final item in highValueElectronics) {
    final dept = extractSkuDepartment(item.sku) ?? 'N/A';
    print(
      '  * ${maskSku(item.sku)} [відділ $dept] ${item.name} — '
      '${calculateItemValue(item).toStringAsFixed(currencyDecimalPlaces)} '
      '$currencyLabel',
    );
  }
  print('');

  final newestRestocks = sortByRestockDate(validProducts, ascending: false);
  print(
    '--- $recentRestocksPreviewCount найсвіжіші постачання '
    '(сортування за датою, ascending: false) ---',
  );
  for (final item in newestRestocks.take(recentRestocksPreviewCount)) {
    print(
      '  * ${formatIsoDate(item.lastRestockedAt)} — ${maskSku(item.sku)} '
      '${item.name} (${item.quantity} шт.)',
    );
  }
  print('');

  final found = findProductBySku(validProducts, sampleExistingSku);
  final missing = findProductBySku(validProducts, sampleMissingSku);
  print(
    'Пошук $sampleExistingSku: '
    '${found == null ? 'не знайдено' : '${found.name} (${found.quantity} шт.)'}',
  );
  print(
    'Пошук $sampleMissingSku: '
    '${missing == null ? 'не знайдено' : missing.name}',
  );
}
