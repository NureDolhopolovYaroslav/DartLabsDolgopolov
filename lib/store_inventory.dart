/// Об'єктно-орієнтована модель складських залишків крамниці (варіант 5, ЛР 2).
///
/// Реалізує незмінну модель [Product] з первинним конструктором Dart 3.13,
/// іменованим та фабричним конструкторами, запечатаною ієрархією станів
/// [StockStatus], домішкою [Auditable] з обмеженням `on`, методами розширення,
/// узагальненим сховищем [Repository], переліченням із членами [ProductCategory],
/// записами та зіставленням зі зразком з охоронцем `when`.
library;

/// Роздільник полів у вхідних рядках CSV.
const String csvSeparator = ';';

/// Очікувана кількість полів у коректному рядку CSV.
const int expectedFieldCount = 6;

/// Мінімально допустима кількість одиниць товару на складі.
const int minQuantity = 0;

/// Максимально допустима кількість одиниць товару на складі.
const int maxQuantity = 10000;

/// Мінімально допустима ціна товару в гривнях.
const double minPrice = 0.01;

/// Максимально допустима ціна товару в гривнях.
const double maxPrice = 500000.0;

/// Поріг низького залишку на складі.
const int lowStockThreshold = 5;

/// Поріг ціни дорогого товару для пріоритетного поповнення.
const double highPriceThreshold = 1000.0;

/// Рекомендований розмір дозамовлення при низькому залишку.
const int defaultReorderBatch = 20;

/// Кількість днів, після якої постачання вважається застарілим.
const int staleSupplyDays = 60;

/// Тривалість застарілого постачання.
const Duration staleSupplyDuration = Duration(days: staleSupplyDays);

/// Кількість відкритих цифр у замаскованому артикулі.
const int visibleSkuSuffixLength = 2;

/// Маска прихованої частини артикула.
const String skuMaskPrefix = '**';

/// Позначення валюти у звітах.
const String currencyLabel = 'грн';

/// Кількість знаків після коми для грошових сум.
const int currencyDecimalPlaces = 2;

/// Ширина року у форматі ISO-дати.
const int isoYearWidth = 4;

/// Ширина місяця та дня у форматі ISO-дати.
const int isoPartWidth = 2;

/// Символ заповнення нулями для дат.
const String datePadChar = '0';

/// Регулярний вираз для перевірки артикула формату `XX(X)-0000`.
final RegExp skuPattern = RegExp(r'^(?<dept>[A-Z]{2,3})-(?<number>\d{4})$');

/// Регулярний вираз для строгої перевірки дати `YYYY-MM-DD`.
final RegExp isoDatePattern = RegExp(
  r'^(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})$',
);

/// Константний набір тестових CSV-рядків предметної області (варіант 5).
const List<String> sampleCsvLines = [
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
  // Навмисно пошкоджені рядки:
  'FD-0500;Рядок без дати;Продукти;10;150.00',
  'EL-0501;Миша оптична;Електроніка;багато;650.00;2026-12-01',
  'FD-0504;Цукор 1 кг;Продукти;30;42.50;2026-02-30',
];

/// Інтерфейс для сутностей, які мають унікальний строковий ідентифікатор.
abstract interface class Identifiable {
  /// Унікальний ідентифікатор сутності.
  String get id;

  /// Людинозрозуміла назва сутності для журналів та звітів.
  String get displayName;
}

/// Абстрактна базова сутність обліку крамниці.
abstract class StoreEntity implements Identifiable {
  /// Створює базову сутність обліку.
  const StoreEntity();
}

/// Домішка аудиту й текстового пошуку з обмеженням `on StoreEntity`.
///
/// Обмеження `on StoreEntity` одночасно:
/// 1) звужує коло класів, до яких можна підмішати [Auditable];
/// 2) відкриває всередині домішки доступ до членів [Identifiable] (`id`, `displayName`).
mixin Auditable on StoreEntity {
  /// Формує уніфіковану мітку запису для журналу аудиту.
  String buildAuditTag() => '[AUDIT:$id] $displayName';

  /// Перевіряє, чи відповідає сутність пошуковому запиту [query] без урахування регістру.
  bool matchesQuery(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return true;
    }
    return id.toLowerCase().contains(normalized) ||
        displayName.toLowerCase().contains(normalized);
  }
}

/// Перелічення товарних категорій із полями, конструктором та методом.
enum ProductCategory {
  /// Електронні товари та аксесуари.
  electronics(label: 'Електроніка', skuPrefix: 'EL', vatRate: 0.20),

  /// Продукти харчування та напої.
  groceries(label: 'Продукти', skuPrefix: 'FD', vatRate: 0.07),

  /// Засоби побутової хімії.
  householdChemicals(label: 'Побутова хімія', skuPrefix: 'CHM', vatRate: 0.20),

  /// Канцелярські товари.
  stationery(label: 'Канцтовари', skuPrefix: 'ST', vatRate: 0.20);

  /// Назва категорії українською мовою.
  final String label;

  /// Префікс артикула для відповідного відділу.
  final String skuPrefix;

  /// Ставка ПДВ (у частках від одиниці).
  final double vatRate;

  /// Створює елемент перелічення з метаданими категорії.
  const ProductCategory({
    required this.label,
    required this.skuPrefix,
    required this.vatRate,
  });

  /// Обчислює ціну [netPrice] із урахуванням ставки ПДВ категорії.
  double priceWithVat(double netPrice) => netPrice * (1 + vatRate);

  /// Шукає категорію за українською назвою або префіксом артикула.
  static ProductCategory? tryParse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final category in ProductCategory.values) {
      if (category.label.toLowerCase() == normalized ||
          category.skuPrefix.toLowerCase() == normalized ||
          category.name.toLowerCase() == normalized) {
        return category;
      }
    }
    return null;
  }
}

/// Розширення вбудованого типу [String] для перевірки й маскування артикулів.
extension SkuStringExtension on String {
  /// Повертає `true`, якщо рядок відповідає шаблону артикула [skuPattern].
  bool get isValidSku => skuPattern.hasMatch(this);

  /// Повертає код відділу з іменованої групи `dept` або `null`.
  String? get skuDepartment => skuPattern.firstMatch(this)?.namedGroup('dept');

  /// Повертає артикул із замаскованими першими цифрами (наприклад `EL-**45`).
  String get maskedSku => replaceAllMapped(skuPattern, (match) {
    if (match is! RegExpMatch) {
      return match.group(0) ?? this;
    }
    final dept = match.namedGroup('dept') ?? '';
    final number = match.namedGroup('number') ?? '';
    final suffix = number.length >= visibleSkuSuffixLength
        ? number.substring(number.length - visibleSkuSuffixLength)
        : number;
    return '$dept-$skuMaskPrefix$suffix';
  });
}

/// Розширення вбудованого типу [DateTime] для форматування та арифметики дат.
extension InventoryDateExtension on DateTime {
  /// Форматує дату у стандартний рядок `YYYY-MM-DD`.
  String toIsoDateString() {
    final y = year.toString().padLeft(isoYearWidth, datePadChar);
    final m = month.toString().padLeft(isoPartWidth, datePadChar);
    final d = day.toString().padLeft(isoPartWidth, datePadChar);
    return '$y-$m-$d';
  }

  /// Повертає кількість повних днів від цієї дати до опорної дати [reference].
  int ageInDaysAt(DateTime reference) => reference.difference(this).inDays;
}

/// Строгий розбір дати формату `YYYY-MM-DD` без тихого переповнення календаря.
DateTime? parseStrictIsoDate(String rawDate) {
  final match = isoDatePattern.firstMatch(rawDate.trim());
  if (match == null) {
    return null;
  }
  final parsed = DateTime.tryParse(rawDate.trim());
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

/// Незмінна об'єктно-орієнтована модель товару на складі крамниці (варіант 5).
///
/// Використовує первинний конструктор Dart 3.13 із фінальними параметрами полів,
/// іменований конструктор [Product.zeroStock], фабричний розбір [Product.fromCsv]
/// та фабричний конструктор із кешем [Product.cached].
class Product({
  required final String sku,
  required final String name,
  required final ProductCategory category,
  required final int quantity,
  required final double price,
  required final DateTime lastRestockedAt,
}) extends StoreEntity with Auditable {
  /// Кеш екземплярів за артикулом для фабричного конструктора [Product.cached].
  static final Map<String, Product> _cache = <String, Product>{};

  /// Перевіряє інваріанти доменної моделі під час створення екземпляра.
  this {
    if (!sku.isValidSku) {
      throw ArgumentError.value(sku, 'sku', 'Некоректний формат артикула');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(
        name,
        'name',
        'Назва товару не може бути порожньою',
      );
    }
    if (quantity < minQuantity || quantity > maxQuantity) {
      throw RangeError.range(quantity, minQuantity, maxQuantity, 'quantity');
    }
    if (price < minPrice || price > maxPrice) {
      throw ArgumentError.value(
        price,
        'price',
        'Ціна поза допустимим діапазоном',
      );
    }
  }

  /// Іменований перенаправляючий конструктор для товару з нульовим залишком.
  Product.zeroStock({
    required String sku,
    required String name,
    required ProductCategory category,
    required double price,
    required DateTime lastRestockedAt,
  }) : this(
         sku: sku,
         name: name,
         category: category,
         quantity: minQuantity,
         price: price,
         lastRestockedAt: lastRestockedAt,
       );

  /// Фабричний іменований конструктор розбору CSV-рядка [line] (заміна парсера з ЛР 1).
  ///
  /// Кидає [FormatException], якщо формат рядка або типи полів некоректні.
  factory Product.fromCsv(String line) {
    final parts = line.split(csvSeparator).map((part) => part.trim()).toList();
    if (parts.length != expectedFieldCount) {
      throw FormatException(
        'Очікувалося $expectedFieldCount полів, отримано ${parts.length}',
        line,
      );
    }

    final sku = parts[0];
    final name = parts[1];
    final category = ProductCategory.tryParse(parts[2]);
    final quantity = int.tryParse(parts[3]);
    final price = double.tryParse(parts[4]);
    final lastRestockedAt = parseStrictIsoDate(parts[5]);

    if (category == null) {
      throw FormatException('Невідома категорія "${parts[2]}"', line);
    }
    if (quantity == null) {
      throw FormatException('Некоректна кількість "${parts[3]}"', line);
    }
    if (price == null) {
      throw FormatException('Некоректна ціна "${parts[4]}"', line);
    }
    if (lastRestockedAt == null) {
      throw FormatException('Некоректна дата "${parts[5]}"', line);
    }

    return Product(
      sku: sku,
      name: name,
      category: category,
      quantity: quantity,
      price: price,
      lastRestockedAt: lastRestockedAt,
    );
  }

  /// Фабричний конструктор із кешуванням: повертає існуючий екземпляр за [sku],
  /// якщо товар із таким артикулом уже кешовано, або створює і зберігає новий.
  factory Product.cached({
    required String sku,
    required String name,
    required ProductCategory category,
    required int quantity,
    required double price,
    required DateTime lastRestockedAt,
  }) {
    return _cache.putIfAbsent(
      sku,
      () => Product(
        sku: sku,
        name: name,
        category: category,
        quantity: quantity,
        price: price,
        lastRestockedAt: lastRestockedAt,
      ),
    );
  }

  /// Очищує внутрішній кеш фабричного конструктора [Product.cached].
  static void clearCache() => _cache.clear();

  /// Поточна кількість кешованих екземплярів.
  static int get cacheSize => _cache.length;

  @override
  String get id => sku;

  @override
  String get displayName => name;

  /// Обчислювана загальна вартість товарної позиції на складі.
  double get totalValue => quantity * price;

  /// Ціна одиниці товару з урахуванням ПДВ відповідної категорії.
  double get priceWithVat => category.priceWithVat(price);

  /// Ознака відсутності товару на складі.
  bool get isOutOfStock => quantity == minQuantity;

  /// Ознака критично низького залишку.
  bool get isLowStock =>
      quantity > minQuantity && quantity <= lowStockThreshold;

  /// Поточний стан залишку товару як елемент запечатаної ієрархії [StockStatus].
  StockStatus get stockStatus {
    if (isOutOfStock) {
      return OutOfStock(
        expectedDelivery: lastRestockedAt.add(const Duration(days: 14)),
      );
    }
    if (isLowStock) {
      return LowStock(
        remainingUnits: quantity,
        reorderQuantity: defaultReorderBatch - quantity,
      );
    }
    return InStock(availableUnits: quantity);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Product &&
            other.sku == sku &&
            other.name == name &&
            other.category == category &&
            other.quantity == quantity &&
            other.price == price &&
            other.lastRestockedAt == lastRestockedAt;
  }

  @override
  int get hashCode =>
      Object.hash(sku, name, category, quantity, price, lastRestockedAt);

  @override
  String toString() =>
      'Product(${sku.maskedSku}, "$name", ${category.label}, '
      '$quantity шт., ${price.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel, '
      '${lastRestockedAt.toIsoDateString()})';
}

/// Постачальник крамниці — інший клас ієрархії, що також підмішує [Auditable].
///
/// Демонструє повторне використання поведінки через домішку в класі,
/// який концептуально не є товаром ([Product]), тому успадкування від [Product]
/// було б архітектурною помилкою.
class Supplier({
  required final String code,
  required final String companyName,
  required final String city,
}) extends StoreEntity with Auditable {
  /// Створює запис про постачальника крамниці.
  this;

  @override
  String get id => code;

  @override
  String get displayName => '$companyName ($city)';

  @override
  String toString() => 'Supplier($code, $companyName, $city)';
}

/// Запечатана ієрархія станів наявності товару на складі.
///
/// Модифікатор `sealed` дозволяє компілятору перевіряти вичерпність усіх гілок
/// у `switch`-виразі без гілки `default`.
sealed class StockStatus {
  /// Створює стан наявності товару.
  const StockStatus();

  /// Поліморфний метод опису рекомендованої дії менеджера складу.
  String recommendAction();
}

/// Стан достатнього запасу товару на складі.
final class InStock extends StockStatus {
  /// Доступна кількість одиниць.
  final int availableUnits;

  /// Створює стан достатнього запасу.
  const InStock({required this.availableUnits});

  @override
  String recommendAction() =>
      'Поповнення не потрібне (в наявності $availableUnits шт.).';
}

/// Стан критично низького залишку товару.
final class LowStock extends StockStatus {
  /// Поточний залишок на складі.
  final int remainingUnits;

  /// Рекомендована кількість дозамовлення.
  final int reorderQuantity;

  /// Створює стан низького залишку.
  const LowStock({required this.remainingUnits, required this.reorderQuantity});

  @override
  String recommendAction() =>
      'Сформувати замовлення на $reorderQuantity шт. (залишилось $remainingUnits шт.).';
}

/// Стан повної відсутності товару на складі.
final class OutOfStock extends StockStatus {
  /// Орієнтовна дата наступного постачання (якщо відома).
  final DateTime? expectedDelivery;

  /// Створює стан відсутності товару.
  const OutOfStock({this.expectedDelivery});

  @override
  String recommendAction() {
    final delivery = expectedDelivery;
    if (delivery == null) {
      return 'Терміново знайти постачальника: товар відсутній.';
    }
    return 'Товар відсутній; очікуване постачання ${delivery.toIsoDateString()}.';
  }
}

/// Обчислює коротку текстову мітку стану [status] через вичерпний `switch`-вираз
/// без гілки `default`.
String describeStockStatus(StockStatus status) => switch (status) {
  InStock(:final availableUnits) => 'У наявності ($availableUnits шт.)',
  LowStock(:final remainingUnits, :final reorderQuantity) =>
    'Малий залишок ($remainingUnits шт., дозамовити $reorderQuantity)',
  OutOfStock(:final expectedDelivery) =>
    expectedDelivery == null
        ? 'Відсутній (дата невідома)'
        : 'Відсутній (поставка ${expectedDelivery.toIsoDateString()})',
};

/// Класифікує пріоритет обробки товару [product] за допомогою зіставлення
/// зі зразком (object pattern) та охоронця `when`.
String classifyRestockPriority(Product product, {DateTime? referenceDate}) {
  final effectiveNow = referenceDate ?? DateTime.now();
  return switch (product) {
    Product(quantity: 0) => 'КРИТИЧНИЙ: позиція відсутня на складі',
    Product(:final quantity, :final price)
        when quantity <= lowStockThreshold && price >= highPriceThreshold =>
      'ТЕРМІНОВИЙ: дорогий товар із малим залишком ($quantity шт.)',
    Product(:final quantity) when quantity <= lowStockThreshold =>
      'ВИСОКИЙ: низький залишок ($quantity шт.)',
    Product(:final lastRestockedAt)
        when effectiveNow.difference(lastRestockedAt) > staleSupplyDuration =>
      'УВАГА: застаріле постачання (${lastRestockedAt.ageInDaysAt(effectiveNow)} дн.)',
    _ => 'НОРМАЛЬНИЙ: штатний рівень запасу',
  };
}

/// Узагальнене сховище сутностей із обмеженням параметра типу `T extends Identifiable`.
///
/// Обмеження `extends Identifiable` гарантує компілятору наявність гетера `id`
/// у будь-якого елемента типу [T], що дозволяє безпечно індексувати їх у [Map].
class Repository<T extends Identifiable> {
  final Map<String, T> _items = <String, T>{};

  /// Додає або оновлює сутність [item] за її ідентифікатором `item.id`.
  void add(T item) => _items[item.id] = item;

  /// Додає всі сутності з колекції [items].
  void addAll(Iterable<T> items) {
    for (final item in items) {
      add(item);
    }
  }

  /// Повертає сутність за ідентифікатором [id] або `null`, якщо її немає.
  T? findById(String id) => _items[id];

  /// Видаляє сутність за ідентифікатором [id] і повертає видалений об'єкт або `null`.
  T? removeById(String id) => _items.remove(id);

  /// Повертає ліниву вибірку сутностей, що задовольняють умову [test].
  Iterable<T> where(bool Function(T) test) => _items.values.where(test);

  /// Повертає незмінний список усіх збережених сутностей.
  List<T> get all => List<T>.unmodifiable(_items.values);

  /// Поточна кількість елементів у сховищі.
  int get length => _items.length;
}

/// Обчислює одразу кілька зведених метрик складу та повертає їх записом (record).
({int skuCount, int totalUnits, double totalValue, double averagePrice})
calculateInventoryMetrics(Iterable<Product> items) {
  final list = items.toList();
  if (list.isEmpty) {
    return (skuCount: 0, totalUnits: 0, totalValue: 0.0, averagePrice: 0.0);
  }

  final totalUnits = list.fold<int>(0, (sum, item) => sum + item.quantity);
  final totalValue = list.fold<double>(
    0.0,
    (sum, item) => sum + item.totalValue,
  );
  final totalPrices = list.fold<double>(0.0, (sum, item) => sum + item.price);

  return (
    skuCount: list.length,
    totalUnits: totalUnits,
    totalValue: totalValue,
    averagePrice: totalPrices / list.length,
  );
}

/// Допоміжний клас-ілюстрація помилки: перевизначено `==`, але навмисно НЕ
/// перевизначено `hashCode` (для експерименту п. 4 порядку виконання ЛР 2).
class BrokenHashProduct {
  /// Артикул товару.
  final String sku;

  /// Назва товару.
  final String name;

  /// Створює демонстраційний об'єкт без перевизначеного `hashCode`.
  const BrokenHashProduct(this.sku, this.name);

  @override
  // ignore: hash_and_equals
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BrokenHashProduct && other.sku == sku && other.name == name;
}
