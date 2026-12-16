/// Файлове JSON-сховище та потокове читання великих файлів через `openRead()`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';

/// Ім'я JSON-файлу сховища за замовчуванням.
const String defaultInventoryFileName = 'inventory.json';

/// Відступ для форматування вихідного JSON-файлу.
const String jsonIndent = '  ';

/// Результат потокового імпорту CSV-файлу.
typedef StreamImportResult = ({
  int totalLines,
  int importedCount,
  int skippedCount,
  List<Product> products,
});

/// Файлове сховище товарів, що зберігає дані у JSON та будує шляхи через `p.join`.
class FileInventoryRepository {
  /// Каталог зберігання файлів даних.
  final String dataDirectory;

  /// Ім'я файлу сховища.
  final String fileName;

  /// Створює файлове сховище у каталозі [dataDirectory].
  const FileInventoryRepository({
    required this.dataDirectory,
    this.fileName = defaultInventoryFileName,
  });

  /// Переносний шлях до JSON-файлу сховища, сформований через `p.join`.
  String get filePath => p.join(dataDirectory, fileName);

  /// Зберігає список товарів [products] у JSON-файл.
  Future<void> saveAll(List<Product> products) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final encoder = const JsonEncoder.withIndent(jsonIndent);
    final payload = encoder.convert(
      products.map((product) => product.toJson()).toList(),
    );
    await file.writeAsString(payload, encoding: utf8);
  }

  /// Завантажує всі товари з JSON-файлу; якщо файлу ще немає, повертає порожній список.
  Future<List<Product>> loadAll() async {
    final file = File(filePath);
    if (!await file.exists()) {
      return <Product>[];
    }

    final rawContent = await file.readAsString(encoding: utf8);
    if (rawContent.trim().isEmpty) {
      return <Product>[];
    }

    final Object? decoded = jsonDecode(rawContent);
    if (decoded is! List<Object?>) {
      throw const FormatException(
        'Кореневий елемент JSON-файлу сховища має бути масивом',
      );
    }

    final result = <Product>[];
    for (final entry in decoded) {
      if (entry is! Map<Object?, Object?>) {
        throw const FormatException(
          'Елемент масиву товарів має бути JSON-об\'єктом',
        );
      }
      final typedMap = entry.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      result.add(Product.fromJson(typedMap));
    }
    return result;
  }

  /// Ініціалізує сховище початковими товарами, якщо файл іще не існує.
  Future<List<Product>> ensureSeeded() async {
    final file = File(filePath);
    if (!await file.exists()) {
      final seed = defaultSeedProducts();
      await saveAll(seed);
      return seed;
    }
    return loadAll();
  }

  /// Шукає товар за артикулом [sku] або повертає `null`.
  Future<Product?> findBySku(String sku) async {
    final items = await loadAll();
    for (final item in items) {
      if (item.sku == sku) {
        return item;
      }
    }
    return null;
  }

  /// Додає або оновлює товар [product] та зберігає оновлений список на диск.
  Future<Product> upsert(Product product) async {
    final items = await loadAll();
    final updated = <Product>[
      for (final existing in items)
        if (existing.sku != product.sku) existing,
      product,
    ];
    await saveAll(updated);
    return product;
  }

  /// Видаляє товар за артикулом [sku]; повертає `true`, якщо позицію знайдено.
  Future<bool> deleteBySku(String sku) async {
    final items = await loadAll();
    final remaining = items.where((item) => item.sku != sku).toList();
    if (remaining.length == items.length) {
      return false;
    }
    await saveAll(remaining);
    return true;
  }

  /// Потоково читає великий текстовий CSV-файл за шляхом [csvPath] через
  /// `openRead()` + `utf8.decoder` + `LineSplitter` без завантаження в пам'ять цілком.
  Future<StreamImportResult> importCsvStreaming(String csvPath) async {
    final file = File(csvPath);
    if (!await file.exists()) {
      throw FileSystemException('CSV-файл не знайдено', csvPath);
    }

    final lines = file
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    var totalLines = 0;
    var skippedCount = 0;
    final parsed = <Product>[];

    await for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) {
        continue;
      }
      totalLines++;
      try {
        parsed.add(Product.fromCsv(trimmed));
      } on FormatException {
        skippedCount++;
      } on ArgumentError {
        skippedCount++;
      }
    }

    return (
      totalLines: totalLines,
      importedCount: parsed.length,
      skippedCount: skippedCount,
      products: parsed,
    );
  }
}
