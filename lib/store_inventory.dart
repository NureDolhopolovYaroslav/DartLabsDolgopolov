/// Бібліотека функцій розбору, валідації та агрегації складських залишків
/// крамниці (варіант 5, лабораторна робота 1).
///
/// У межах лабораторної роботи 1 класи навмисно не використовуються:
/// сутності предметної області подано записами ([ProductRecord]),
/// а обробку реалізовано чистими функціями та конвеєрами [Iterable].
library;

/// Запис про товар на складі крамниці (варіант 5).
typedef ProductRecord = ({
  String sku,
  String name,
  String category,
  int quantity,
  double price,
  DateTime lastRestockedAt,
});

/// Результат розбору одного вхідного рядка CSV без використання винятків.
typedef ParseOutcome = ({ProductRecord? product, String? error});

/// Зведена статистика цін товарів.
typedef PriceStats = ({double average, double min, double max});

/// Агрегована статистика для однієї товарної категорії.
typedef CategorySummary = ({
  int skuCount,
  int totalUnits,
  double totalValue,
  double averagePrice,
});

/// Стан лічильника оброблених і відхилених записів.
typedef CounterSnapshot = ({int accepted, int rejected, int total});

/// Набір замикань для підрахунку оброблених та відхилених записів.
typedef ProcessingCounter = ({
  void Function() markAccepted,
  void Function() markRejected,
  CounterSnapshot Function() snapshot,
});

/// Роздільник полів у вхідних рядках CSV.
const String csvSeparator = ';';

/// Очікувана кількість полів у коректному рядку про товар.
const int expectedFieldCount = 6;

/// Мінімально допустима кількість одиниць товару на складі.
const int minQuantity = 0;

/// Максимально допустима кількість одиниць товару на складі.
const int maxQuantity = 10000;

/// Мінімально допустима ціна одиниці товару в гривнях.
const double minPrice = 0.01;

/// Максимально допустима ціна одиниці товару в гривнях.
const double maxPrice = 500000.0;

/// Поріг критично низького залишку на складі (одиниць).
const int lowStockThreshold = 5;

/// Кількість записів у рейтингу звіту за замовчуванням.
const int defaultTopCount = 5;

/// Роздільник колонок у текстовому звіті за замовчуванням.
const String defaultReportSeparator = ' | ';

/// Кількість днів, після якої постачання вважається застарілим.
const int staleSupplyDays = 60;

/// Тривалість, після якої постачання вважається застарілим.
const Duration staleSupplyDuration = Duration(days: staleSupplyDays);

/// Мінімально допустимий рік останнього постачання.
const int earliestValidYear = 2020;

/// Кількість відкритих цифр наприкінці замаскованого артикула.
const int visibleSkuSuffixLength = 2;

/// Маска для прихованої частини номера артикула.
const String skuMaskPrefix = '**';

/// Назва категорії електроніки для прикладів фільтрації.
const String electronicsCategory = 'Електроніка';

/// Кількість знаків після коми для форматування грошових сум.
const int currencyDecimalPlaces = 2;

/// Позначення валюти у текстовому звіті.
const String currencyLabel = 'грн';

/// Регулярний вираз формату артикула товару з іменованими групами.
///
/// Очікується код відділу з 2–3 великих латинських літер, дефіс і 4 цифри,
/// наприклад `EL-0042` або `CHM-1024`.
final RegExp skuPattern = RegExp(r'^(?<dept>[A-Z]{2,3})-(?<number>\d{4})$');

/// Регулярний вираз для строгої перевірки дати у форматі `YYYY-MM-DD`.
final RegExp isoDatePattern = RegExp(
  r'^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$',
);

/// Константний набір вхідних даних про складські залишки (20 рядків).
///
/// Формат рядка: `артикул;назва;категорія;кількість;ціна;дата_постачання`.
/// Містить 13 повністю валідних записів, 2 синтаксично коректні записи
/// з порушенням бізнес-правил валідації та 5 навмисно пошкоджених рядків.
const List<String> rawInventoryLines = [
  'EL-0012;Навушники бездротові;Електроніка;18;1499.50;2026-12-10',
  'EL-0045;Клавіатура механічна;Електроніка;4;2850.00;2026-11-28',
  'EL-0089;Кабель USB-C 2м;Електроніка;65;249.00;2026-12-20',
  'EL-0103;Павербанк 20000 мАг;Електроніка;0;1690.00;2026-09-15',
  'FD-0201;Кава зернова 1 кг;Продукти;24;680.00;2026-12-18',
  'FD-0215;Чай зелений листовий;Продукти;3;195.50;2026-10-01',
  'FD-0230;Олія оливкова 0.5л;Продукти;15;420.00;2026-12-05',
  'FD-0244;Мед гречаний 500г;Продукти;9;310.00;2026-08-20',
  'CHM-0301;Гель для прання 2л;Побутова хімія;32;345.00;2026-12-12',
  'CHM-0318;Засіб для посуду;Побутова хімія;5;118.40;2026-11-30',
  'CHM-0329;Капсули для посудомийки;Побутова хімія;12;590.00;2026-09-25',
  'ST-0404;Папір офісний A4;Канцтовари;40;265.00;2026-12-15',
  'ST-0419;Блокнот А5 у клітинку;Канцтовари;2;145.00;2026-10-10',
  // Записи, що розбираються синтаксично, але порушують правила валідації:
  'BAD123;Невалідний артикул і кількість;Канцтовари;-4;0.00;2026-12-01',
  'EL-0999;Постачання з майбутнього;Електроніка;7;990.00;2027-03-15',
  // Навмисно пошкоджені рядки (відсутнє поле, нечислові поля, некоректні дати):
  'FD-0500;Рядок без дати постачання;Продукти;10;150.00',
  'EL-0501;Миша оптична;Електроніка;багато;650.00;2026-12-01',
  'CHM-0502;Мило рідке;Побутова хімія;14;дорого;2026-12-02',
  'ST-0503;Маркер перманентний;Канцтовари;20;45.00;не-дата',
  'FD-0504;Цукор 1 кг;Продукти;30;42.50;2026-02-30',
];

/// Розбирає дату у строгому форматі `YYYY-MM-DD` без тихого переповнення.
///
/// Повертає `null`, якщо рядок [rawDate] не відповідає формату або описує
/// неіснуючу календарну дату (наприклад, `2026-02-30`).
DateTime? parseStrictIsoDate(String rawDate) {
  final match = isoDatePattern.firstMatch(rawDate);
  if (match == null) {
    return null;
  }

  final parsed = DateTime.tryParse(rawDate);
  if (parsed == null) {
    return null;
  }

  final year = int.tryParse(match.namedGroup('year') ?? '');
  final month = int.tryParse(match.namedGroup('month') ?? '');
  final day = int.tryParse(match.namedGroup('day') ?? '');
  if (year == null || month == null || day == null) {
    return null;
  }

  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    return null;
  }

  return parsed;
}

/// Розбирає один CSV-рядок [line] у запис про товар [ProductRecord].
///
/// Не використовує `try/catch` для очікуваних помилок формату: усі числові
/// поля та дата перетворюються через `tryParse`, а у разі помилки повертається
/// запис із порожнім полем `product` та текстовим описом у `error`.
ParseOutcome parseInventoryLine(String line) {
  final parts = line.split(csvSeparator).map((part) => part.trim()).toList();
  if (parts.length != expectedFieldCount) {
    return (
      product: null,
      error:
          'Очікувалося $expectedFieldCount полів, отримано ${parts.length}: "$line"',
    );
  }

  final sku = parts[0];
  final name = parts[1];
  final category = parts[2];
  final quantity = int.tryParse(parts[3]);
  final price = double.tryParse(parts[4]);
  final lastRestockedAt = parseStrictIsoDate(parts[5]);

  if (quantity == null) {
    return (
      product: null,
      error: 'Некоректна цілочисельна кількість "${parts[3]}" у рядку "$sku"',
    );
  }

  if (price == null) {
    return (
      product: null,
      error: 'Некоректна числова ціна "${parts[4]}" у рядку "$sku"',
    );
  }

  if (lastRestockedAt == null) {
    return (
      product: null,
      error: 'Некоректна дата постачання "${parts[5]}" у рядку "$sku"',
    );
  }

  return (
    product: (
      sku: sku,
      name: name,
      category: category,
      quantity: quantity,
      price: price,
      lastRestockedAt: lastRestockedAt,
    ),
    error: null,
  );
}

/// Перевіряє, чи відповідає артикул [sku] формату [skuPattern].
bool isValidSku(String sku) => skuPattern.hasMatch(sku);

/// Повертає код відділу з іменованої групи `dept` артикула [sku] або `null`.
String? extractSkuDepartment(String sku) {
  final match = skuPattern.firstMatch(sku);
  return match?.namedGroup('dept');
}

/// Маскує цифрову частину артикула [sku] за допомогою [String.replaceAllMapped].
///
/// Наприклад, `EL-0042` перетворюється на `EL-**42`. Якщо рядок не відповідає
/// шаблону [skuPattern], він повертається без змін.
String maskSku(String sku) {
  return sku.replaceAllMapped(skuPattern, (match) {
    if (match is! RegExpMatch) {
      return match.group(0) ?? sku;
    }
    final dept = match.namedGroup('dept') ?? '';
    final number = match.namedGroup('number') ?? '';
    final suffix = number.length >= visibleSkuSuffixLength
        ? number.substring(number.length - visibleSkuSuffixLength)
        : number;
    return '$dept-$skuMaskPrefix$suffix';
  });
}

/// Перевіряє діапазони значень та формат полів товару [product].
///
/// Повертає перелік виявлених порушень; порожній список означає, що запис
/// пройшов усі перевірки.
List<String> validateProduct(ProductRecord product, {DateTime? referenceDate}) {
  final effectiveNow = referenceDate ?? DateTime.now();
  final violations = <String>[];

  if (!isValidSku(product.sku)) {
    violations.add('Артикул "${product.sku}" не відповідає формату XX(X)-0000');
  }

  if (product.name.isEmpty) {
    violations.add('Назва товару не може бути порожньою');
  }

  if (product.category.isEmpty) {
    violations.add('Категорія товару не може бути порожньою');
  }

  if (product.quantity < minQuantity || product.quantity > maxQuantity) {
    violations.add(
      'Кількість ${product.quantity} виходить за межі [$minQuantity..$maxQuantity]',
    );
  }

  if (product.price < minPrice || product.price > maxPrice) {
    violations.add(
      'Ціна ${product.price} виходить за межі [$minPrice..$maxPrice]',
    );
  }

  if (product.lastRestockedAt.year < earliestValidYear) {
    violations.add('Дата постачання раніше $earliestValidYear року');
  }

  if (product.lastRestockedAt.isAfter(effectiveNow)) {
    violations.add(
      'Дата постачання ${formatIsoDate(product.lastRestockedAt)} у майбутньому',
    );
  }

  return violations;
}

/// Обчислює загальну вартість товарної позиції [product].
double calculateItemValue(ProductRecord product) =>
    product.quantity * product.price;

/// Конвеєр 1: обчислює сумарну вартість товарів, що є в наявності (`quantity > 0`).
double calculateInStockTotalValue(Iterable<ProductRecord> items) {
  return items
      .where((product) => product.quantity > minQuantity)
      .map(calculateItemValue)
      .fold<double>(0.0, (sum, value) => sum + value);
}

/// Конвеєр 2: формує список попереджень про товари з низьким залишком.
List<String> buildLowStockAlerts(
  Iterable<ProductRecord> items, {
  int threshold = lowStockThreshold,
}) {
  return items
      .where((product) => product.quantity <= threshold)
      .map(
        (product) =>
            '${maskSku(product.sku)} (${product.name}) — залишок: ${product.quantity} шт.',
      )
      .toList();
}

/// Конвеєр 3: обчислює середню, мінімальну та максимальну ціну через [Iterable.fold].
///
/// Повертає `null`, якщо колекція [items] порожня.
PriceStats? calculatePriceStats(Iterable<ProductRecord> items) {
  final prices = items.map((product) => product.price).toList();
  if (prices.isEmpty) {
    return null;
  }

  final initial = (sum: 0.0, min: prices.first, max: prices.first, count: 0);

  final aggregated = prices.fold(
    initial,
    (acc, price) => (
      sum: acc.sum + price,
      min: price < acc.min ? price : acc.min,
      max: price > acc.max ? price : acc.max,
      count: acc.count + 1,
    ),
  );

  return (
    average: aggregated.sum / aggregated.count,
    min: aggregated.min,
    max: aggregated.max,
  );
}

/// Безпечно шукає товар за артикулом [sku], повертаючи `null`, якщо не знайдено.
ProductRecord? findProductBySku(Iterable<ProductRecord> items, String sku) {
  return items.cast<ProductRecord?>().firstWhere(
    (product) => product?.sku == sku,
    orElse: () => null,
  );
}

/// Групує товари [items] у словник за назвою категорії.
Map<String, List<ProductRecord>> groupByCategory(
  Iterable<ProductRecord> items,
) {
  final grouped = <String, List<ProductRecord>>{};
  for (final product in items) {
    grouped.putIfAbsent(product.category, () => <ProductRecord>[]).add(product);
  }
  return grouped;
}

/// Обчислює агреговані показники для кожної категорії з [grouped].
Map<String, CategorySummary> summarizeCategories(
  Map<String, List<ProductRecord>> grouped,
) {
  return grouped.map((category, products) {
    final totalUnits = products
        .map((product) => product.quantity)
        .fold<int>(0, (sum, qty) => sum + qty);
    final totalValue = products
        .map(calculateItemValue)
        .fold<double>(0.0, (sum, value) => sum + value);
    final sumPrices = products
        .map((product) => product.price)
        .fold<double>(0.0, (sum, price) => sum + price);
    final averagePrice = products.isEmpty ? 0.0 : sumPrices / products.length;

    return MapEntry(category, (
      skuCount: products.length,
      totalUnits: totalUnits,
      totalValue: totalValue,
      averagePrice: averagePrice,
    ));
  });
}

/// Повертає нову копію [items], відсортовану за загальною вартістю позиції.
List<ProductRecord> sortByTotalValue(
  List<ProductRecord> items, {
  bool ascending = false,
}) {
  final copy = [...items];
  copy.sort((a, b) {
    final comparison = calculateItemValue(a).compareTo(calculateItemValue(b));
    return ascending ? comparison : -comparison;
  });
  return copy;
}

/// Повертає нову копію [items], відсортовану за датою останнього постачання.
List<ProductRecord> sortByRestockDate(
  List<ProductRecord> items, {
  bool ascending = true,
}) {
  final copy = [...items];
  copy.sort((a, b) {
    final comparison = a.lastRestockedAt.compareTo(b.lastRestockedAt);
    return ascending ? comparison : -comparison;
  });
  return copy;
}

/// Створює набір замикань для підрахунку прийнятих і відхилених рядків.
///
/// Замикання захоплюють локальні змінні `accepted` і `rejected` із лексичної
/// області видимості функції та зберігають їхній стан між викликами.
ProcessingCounter createProcessingCounter() {
  var accepted = 0;
  var rejected = 0;

  return (
    markAccepted: () => accepted++,
    markRejected: () => rejected++,
    snapshot: () =>
        (accepted: accepted, rejected: rejected, total: accepted + rejected),
  );
}

/// Фабрика предикатів: повертає замикання для фільтрації товарів за категорією
/// та мінімальною вартістю залишку.
///
/// Повернена функція захоплює параметри [category] та [minTotalValue].
bool Function(ProductRecord) createCategoryValuePredicate({
  required String category,
  double minTotalValue = 0.0,
}) {
  return (product) =>
      product.category == category &&
      calculateItemValue(product) >= minTotalValue;
}

/// Обчислює вік останнього постачання товару [product] у повних днях.
int calculateSupplyAgeDays(ProductRecord product, {DateTime? referenceDate}) {
  final effectiveNow = referenceDate ?? DateTime.now();
  return effectiveNow.difference(product.lastRestockedAt).inDays;
}

/// Повертає перелік товарів, постачання яких старше за [maxAge].
List<ProductRecord> findStaleProducts(
  Iterable<ProductRecord> items, {
  Duration maxAge = staleSupplyDuration,
  DateTime? referenceDate,
}) {
  final effectiveNow = referenceDate ?? DateTime.now();
  return items
      .where(
        (product) => effectiveNow.difference(product.lastRestockedAt) > maxAge,
      )
      .toList();
}

/// Форматує дату [date] у рядок стандарту `YYYY-MM-DD`.
String formatIsoDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Формує текстовий звіт про складські залишки за списком [items].
///
/// Використовує [StringBuffer] замість конкатенації рядків у циклі та підтримує
/// налаштування виводу через іменовані параметри зі значеннями за замовчуванням.
String buildInventoryReport(
  List<ProductRecord> items, {
  int topCount = defaultTopCount,
  bool ascending = false,
  String separator = defaultReportSeparator,
  DateTime? referenceDate,
}) {
  final effectiveNow = referenceDate ?? DateTime.now();
  final buffer = StringBuffer()
    ..writeln('=== ЗВІТ ПРО СКЛАДСЬКІ ЗАЛИШКИ КРАМНИЦІ ===')
    ..writeln('Дата формування: ${formatIsoDate(effectiveNow)}')
    ..writeln('Валідних товарних позицій: ${items.length}')
    ..writeln(
      'Загальна вартість товарів у наявності: '
      '${calculateInStockTotalValue(items).toStringAsFixed(currencyDecimalPlaces)} '
      '$currencyLabel',
    );

  final priceStats = calculatePriceStats(items);
  if (priceStats != null) {
    buffer.writeln(
      'Ціни: мін. ${priceStats.min.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel, '
      'середня ${priceStats.average.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel, '
      'макс. ${priceStats.max.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
    );
  }

  final sortedByValue = sortByTotalValue(items, ascending: ascending);
  final directionLabel = ascending ? 'за зростанням' : 'за спаданням';
  buffer
    ..writeln()
    ..writeln(
      '--- Топ-$topCount позицій за вартістю залишку ($directionLabel) ---',
    );

  for (final product in sortedByValue.take(topCount)) {
    final ageDays = calculateSupplyAgeDays(
      product,
      referenceDate: effectiveNow,
    );
    final totalValue = calculateItemValue(product);
    buffer.writeln(
      [
        maskSku(product.sku),
        product.name,
        product.category,
        '${product.quantity} шт.',
        '${totalValue.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
        'вік: $ageDays дн.',
      ].join(separator),
    );
  }

  final grouped = groupByCategory(items);
  final summaries = summarizeCategories(grouped);
  buffer
    ..writeln()
    ..writeln('--- Підсумок за категоріями ---');
  for (final entry in summaries.entries) {
    final stats = entry.value;
    buffer.writeln(
      '${entry.key}$separator'
      'позицій: ${stats.skuCount}$separator'
      'одиниць: ${stats.totalUnits}$separator'
      'сума: ${stats.totalValue.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel$separator'
      'сер. ціна: ${stats.averagePrice.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
    );
  }

  final lowStock = buildLowStockAlerts(items);
  buffer
    ..writeln()
    ..writeln(
      '--- Позиції з критично низьким залишком (<= $lowStockThreshold шт.) ---',
    );
  for (final alert in lowStock) {
    buffer.writeln('  * $alert');
  }

  final staleProducts = findStaleProducts(items, referenceDate: effectiveNow);
  buffer
    ..writeln()
    ..writeln('--- Застарілі постачання (> $staleSupplyDays днів) ---');
  for (final product in sortByRestockDate(staleProducts)) {
    final ageDays = calculateSupplyAgeDays(
      product,
      referenceDate: effectiveNow,
    );
    buffer.writeln(
      '  * ${maskSku(product.sku)} (${product.name}) — '
      'останнє постачання ${formatIsoDate(product.lastRestockedAt)} ($ageDays дн. тому)',
    );
  }

  return buffer.toString();
}
