/// Доменні моделі складу з ЛР 2, розширені для асинхронної роботи в ЛР 3.
library;

/// Роздільник полів CSV.
const String csvSeparator = ';';

/// Очікувана кількість полів у CSV-рядку.
const int expectedFieldCount = 6;

/// Мінімальна кількість одиниць товару.
const int minQuantity = 0;

/// Максимальна кількість одиниць товару.
const int maxQuantity = 10000;

/// Мінімальна ціна товару.
const double minPrice = 0.01;

/// Максимальна ціна товару.
const double maxPrice = 500000.0;

/// Поріг низького залишку.
const int lowStockThreshold = 5;

/// Кількість відкритих цифр у замаскованому артикулі.
const int visibleSkuSuffixLength = 2;

/// Маска для артикула.
const String skuMaskPrefix = '**';

/// Позначення валюти.
const String currencyLabel = 'грн';

/// Кількість знаків після коми для цін.
const int currencyDecimalPlaces = 2;

/// Шаблон коректного артикула `XX(X)-0000`.
final RegExp skuPattern = RegExp(r'^(?<dept>[A-Z]{2,3})-(?<number>\d{4})$');

/// Інтерфейс сутності з унікальним ідентифікатором.
abstract interface class Identifiable {
  /// Унікальний ідентифікатор сутності.
  String get id;

  /// Назва для відображення.
  String get displayName;
}

/// Перелічення товарних категорій із метаданими.
enum ProductCategory {
  /// Електронні товари.
  electronics(label: 'Електроніка', skuPrefix: 'EL', vatRate: 0.20),

  /// Продукти харчування.
  groceries(label: 'Продукти', skuPrefix: 'FD', vatRate: 0.07),

  /// Побутова хімія.
  householdChemicals(label: 'Побутова хімія', skuPrefix: 'CHM', vatRate: 0.20),

  /// Канцтовари.
  stationery(label: 'Канцтовари', skuPrefix: 'ST', vatRate: 0.20);

  /// Назва категорії українською.
  final String label;

  /// Префікс артикула.
  final String skuPrefix;

  /// Ставка ПДВ.
  final double vatRate;

  /// Створює категорію.
  const ProductCategory({
    required this.label,
    required this.skuPrefix,
    required this.vatRate,
  });

  /// Обчислює ціну з ПДВ.
  double priceWithVat(double basePrice) => basePrice * (1 + vatRate);
}

/// Незмінна модель товару крамниці (первинний конструктор Dart 3.13).
class Product({
  required final String sku,
  required final String name,
  required final ProductCategory category,
  required final int quantity,
  required final double price,
  required final DateTime lastRestockedAt,
}) implements Identifiable {
  /// Перевіряє коректність параметрів товару.
  this {
    if (!skuPattern.hasMatch(sku)) {
      throw ArgumentError.value(sku, 'sku', 'Некоректний артикул');
    }
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Порожня назва товару');
    }
    if (quantity < minQuantity || quantity > maxQuantity) {
      throw RangeError.range(quantity, minQuantity, maxQuantity, 'quantity');
    }
    if (price < minPrice || price > maxPrice) {
      throw ArgumentError.value(price, 'price', 'Некоректна ціна');
    }
  }

  @override
  String get id => sku;

  @override
  String get displayName => name;

  /// Загальна вартість товарної позиції.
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

/// Базовий запечатаний тип подій зміни стану складських залишків.
sealed class InventoryEvent {
  /// Артикул товару, якого стосується подія.
  final String sku;

  /// Час формування події.
  final DateTime occurredAt;

  /// Створює складську подію.
  const InventoryEvent({required this.sku, required this.occurredAt});
}

/// Подія надходження товару на склад.
final class StockReceivedEvent extends InventoryEvent {
  /// Кількість отриманих одиниць.
  final int delta;

  /// Створює подію надходження.
  const StockReceivedEvent({
    required super.sku,
    required super.occurredAt,
    required this.delta,
  });

  @override
  String toString() => 'StockReceived($sku, +$delta шт.)';
}

/// Подія списання або продажу товару.
final class StockDispatchedEvent extends InventoryEvent {
  /// Кількість списаних одиниць.
  final int delta;

  /// Створює подію списання.
  const StockDispatchedEvent({
    required super.sku,
    required super.occurredAt,
    required this.delta,
  });

  @override
  String toString() => 'StockDispatched($sku, -$delta шт.)';
}

/// Подія критично низького залишку.
final class LowStockWarningEvent extends InventoryEvent {
  /// Залишок одиниць на момент попередження.
  final int remaining;

  /// Створює попередження про низький залишок.
  const LowStockWarningEvent({
    required super.sku,
    required super.occurredAt,
    required this.remaining,
  });

  @override
  String toString() => 'LowStockWarning($sku, залишок: $remaining шт.)';
}

/// Початковий набір тестових товарів для асинхронного сховища.
List<Product> createSampleProducts() => [
  Product(
    sku: 'EL-0012',
    name: 'Навушники бездротові',
    category: ProductCategory.electronics,
    quantity: 18,
    price: 1499.50,
    lastRestockedAt: DateTime(2026, 12, 10),
  ),
  Product(
    sku: 'EL-0045',
    name: 'Клавіатура механічна',
    category: ProductCategory.electronics,
    quantity: 4,
    price: 2850.00,
    lastRestockedAt: DateTime(2026, 11, 28),
  ),
  Product(
    sku: 'FD-0201',
    name: 'Кава зернова 1 кг',
    category: ProductCategory.groceries,
    quantity: 24,
    price: 680.00,
    lastRestockedAt: DateTime(2026, 12, 18),
  ),
  Product(
    sku: 'CHM-0301',
    name: 'Гель для прання 2л',
    category: ProductCategory.householdChemicals,
    quantity: 32,
    price: 345.00,
    lastRestockedAt: DateTime(2026, 12, 12),
  ),
  Product(
    sku: 'ST-0419',
    name: 'Блокнот А5 у клітинку',
    category: ProductCategory.stationery,
    quantity: 2,
    price: 145.00,
    lastRestockedAt: DateTime(2026, 10, 10),
  ),
];
