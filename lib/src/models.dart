/// Доменні моделі складу з ручною серіалізацією та десеріалізацією JSON.
library;

/// Мінімальна кількість одиниць товару.
const int minQuantity = 0;

/// Максимальна кількість одиниць товару.
const int maxQuantity = 10000;

/// Мінімальна ціна одиниці товару.
const double minPrice = 0.01;

/// Максимальна ціна одиниці товару.
const double maxPrice = 500000.0;

/// Поріг критично низького залишку.
const int lowStockThreshold = 5;

/// Позначення валюти у звітах.
const String currencyLabel = 'грн';

/// Кількість знаків після коми для цін.
const int currencyDecimalPlaces = 2;

/// Роздільник полів у файлах CSV.
const String csvSeparator = ';';

/// Очікувана кількість полів у CSV-рядку товару.
const int expectedCsvFieldCount = 6;

/// Шаблон валідного артикула `XX(X)-0000`.
final RegExp skuPattern = RegExp(r'^(?<dept>[A-Z]{2,3})-(?<number>\d{4})$');

/// Інтерфейс сутності з унікальним ідентифікатором.
abstract interface class Identifiable {
  /// Унікальний ідентифікатор сутності.
  String get id;

  /// Людинозрозуміла назва сутності.
  String get displayName;
}

/// Перелічення товарних категорій крамниці.
enum ProductCategory {
  /// Електроніка та аксесуари.
  electronics(label: 'Електроніка', skuPrefix: 'EL', vatRate: 0.20),

  /// Продукти харчування.
  groceries(label: 'Продукти', skuPrefix: 'FD', vatRate: 0.07),

  /// Побутова хімія.
  householdChemicals(label: 'Побутова хімія', skuPrefix: 'CHM', vatRate: 0.20),

  /// Канцелярські товари.
  stationery(label: 'Канцтовари', skuPrefix: 'ST', vatRate: 0.20);

  /// Назва категорії українською.
  final String label;

  /// Префікс артикула.
  final String skuPrefix;

  /// Ставка ПДВ.
  final double vatRate;

  /// Створює категорію товару.
  const ProductCategory({
    required this.label,
    required this.skuPrefix,
    required this.vatRate,
  });

  /// Обчислює ціну з ПДВ.
  double priceWithVat(double basePrice) => basePrice * (1 + vatRate);

  /// Розпізнає категорію за назвою enum, українською назвою або префіксом SKU.
  static ProductCategory? tryParse(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final category in ProductCategory.values) {
      if (category.name.toLowerCase() == normalized ||
          category.label.toLowerCase() == normalized ||
          category.skuPrefix.toLowerCase() == normalized) {
        return category;
      }
    }
    return null;
  }
}

/// Незмінна доменна модель товару на складі крамниці (варіант 5).
class Product({
  required final String sku,
  required final String name,
  required final ProductCategory category,
  required final int quantity,
  required final double price,
  required final DateTime lastRestockedAt,
}) implements Identifiable {
  /// Перевіряє доменні інваріанти моделі.
  this {
    if (!skuPattern.hasMatch(sku)) {
      throw ArgumentError.value(
        sku,
        'sku',
        'Артикул має відповідати XX(X)-0000',
      );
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
      throw ArgumentError.value(price, 'price', 'Ціна поза допустимими межами');
    }
  }

  /// Десеріалізує товар із JSON-об'єкта [json] вручну з явними приведеннями типів.
  ///
  /// Кидає [FormatException] або [ArgumentError], якщо обов'язкові поля
  /// відсутні, мають некоректний тип або порушують доменні обмеження.
  factory Product.fromJson(Map<String, Object?> json) {
    final rawSku = json['sku'];
    final rawName = json['name'];
    final rawCategory = json['category'];
    final rawQuantity = json['quantity'];
    final rawPrice = json['price'];
    final rawDate = json['lastRestockedAt'];

    if (rawSku is! String ||
        rawName is! String ||
        rawCategory is! String ||
        rawQuantity is! int ||
        rawPrice is! num ||
        rawDate is! String) {
      throw const FormatException(
        'Некоректні типи або відсутні обов\'язкові поля JSON для Product',
      );
    }

    final category = ProductCategory.tryParse(rawCategory);
    if (category == null) {
      throw FormatException('Невідома категорія товару: "$rawCategory"');
    }

    final parsedDate = DateTime.tryParse(rawDate);
    if (parsedDate == null) {
      throw FormatException('Некоректний формат дати ISO-8601: "$rawDate"');
    }

    return Product(
      sku: rawSku,
      name: rawName,
      category: category,
      quantity: rawQuantity,
      price: rawPrice.toDouble(),
      lastRestockedAt: parsedDate,
    );
  }

  /// Розбирає CSV-рядок [line] у модель [Product].
  factory Product.fromCsv(String line) {
    final parts = line.split(csvSeparator).map((part) => part.trim()).toList();
    if (parts.length != expectedCsvFieldCount) {
      throw FormatException(
        'Очікувалося $expectedCsvFieldCount полів, отримано ${parts.length}',
        line,
      );
    }

    final category = ProductCategory.tryParse(parts[2]);
    final quantity = int.tryParse(parts[3]);
    final price = double.tryParse(parts[4]);
    final date = DateTime.tryParse(parts[5]);

    if (category == null || quantity == null || price == null || date == null) {
      throw FormatException('Некоректні дані у CSV-рядку', line);
    }

    return Product(
      sku: parts[0],
      name: parts[1],
      category: category,
      quantity: quantity,
      price: price,
      lastRestockedAt: date,
    );
  }

  /// Серіалізує модель у JSON-сумісний словник вручну.
  Map<String, Object?> toJson() => <String, Object?>{
    'sku': sku,
    'name': name,
    'category': category.name,
    'categoryLabel': category.label,
    'quantity': quantity,
    'price': price,
    'totalValue': totalValue,
    'lastRestockedAt': lastRestockedAt.toIso8601String(),
  };

  @override
  String get id => sku;

  @override
  String get displayName => name;

  /// Загальна вартість позиції на складі.
  double get totalValue => quantity * price;

  /// Ознака низького залишку.
  bool get isLowStock => quantity <= lowStockThreshold;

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
      'Product($sku, "$name", ${category.label}, $quantity шт., '
      '${price.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel)';
}

/// Стартовий набір товарів крамниці для ініціалізації сховища.
List<Product> defaultSeedProducts() => [
  Product(
    sku: 'EL-0012',
    name: 'Навушники бездротові',
    category: ProductCategory.electronics,
    quantity: 18,
    price: 1499.50,
    lastRestockedAt: DateTime.utc(2026, 12, 10),
  ),
  Product(
    sku: 'EL-0045',
    name: 'Клавіатура механічна',
    category: ProductCategory.electronics,
    quantity: 4,
    price: 2850.00,
    lastRestockedAt: DateTime.utc(2026, 11, 28),
  ),
  Product(
    sku: 'FD-0201',
    name: 'Кава зернова 1 кг',
    category: ProductCategory.groceries,
    quantity: 24,
    price: 680.00,
    lastRestockedAt: DateTime.utc(2026, 12, 18),
  ),
  Product(
    sku: 'CHM-0301',
    name: 'Гель для прання 2л',
    category: ProductCategory.householdChemicals,
    quantity: 32,
    price: 345.00,
    lastRestockedAt: DateTime.utc(2026, 12, 12),
  ),
  Product(
    sku: 'ST-0419',
    name: 'Блокнот А5 у клітинку',
    category: ProductCategory.stationery,
    quantity: 2,
    price: 145.00,
    lastRestockedAt: DateTime.utc(2026, 10, 10),
  ),
];
