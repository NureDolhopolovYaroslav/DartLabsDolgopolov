/// Консольний інтерфейс (CLI) із розбором аргументів через `package:args`.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

import 'models.dart';
import 'remote_client.dart';
import 'storage.dart';

/// Код успішного завершення програми.
const int exitCodeSuccess = 0;

/// Код завершення при помилці аргументів командного рядка.
const int exitCodeUsageError = 64;

/// Код завершення при помилці вводу-виводу або мережі.
const int exitCodeRuntimeError = 1;

/// Каталог зберігання JSON-файлу за замовчуванням.
const String defaultDataDirectory = 'data';

/// Будує парсер аргументів командного рядка з командами та опціями.
ArgParser buildArgParser() {
  final listParser = ArgParser()
    ..addOption(
      'category',
      abbr: 'c',
      help: 'Фільтр за категорією (electronics, groceries, householdChemicals, stationery).',
    )
    ..addFlag(
      'low-stock',
      negatable: false,
      help: 'Показати лише товари з критично низьким залишком.',
    );

  final statsParser = ArgParser();

  final importParser = ArgParser()
    ..addOption(
      'file',
      abbr: 'f',
      help: 'Шлях до CSV-файлу для потокового імпорту через openRead().',
    );

  final syncParser = ArgParser()
    ..addOption(
      'limit',
      abbr: 'l',
      defaultsTo: '$defaultRemoteFetchLimit',
      help: 'Кількість товарів для завантаження із зовнішнього REST API.',
    );

  return ArgParser()
    ..addFlag(
      'help',
      abbr: 'h',
      negatable: false,
      help: 'Вивести довідку щодо команд та опцій.',
    )
    ..addOption(
      'data-dir',
      abbr: 'd',
      defaultsTo: defaultDataDirectory,
      help: 'Каталог для JSON-файлу сховища.',
    )
    ..addCommand('list', listParser)
    ..addCommand('stats', statsParser)
    ..addCommand('import', importParser)
    ..addCommand('sync', syncParser);
}

/// Виконує CLI-команду на основі аргументів [arguments] і повертає код завершення.
///
/// Усі повідомлення про помилки записуються в [errSink] (за замовчуванням `stderr`),
/// а звичайний вивід — в [outSink] (за замовчуванням `stdout`).
Future<int> runCli(
  List<String> arguments, {
  StringSink? outSink,
  StringSink? errSink,
  http.Client? httpClient,
}) async {
  final out = outSink ?? stdout;
  final err = errSink ?? stderr;
  final parser = buildArgParser();

  final ArgResults results;
  try {
    results = parser.parse(arguments);
  } on FormatException catch (e) {
    err.writeln('Помилка аргументів: ${e.message}');
    _printUsage(err, parser);
    return exitCodeUsageError;
  }

  if (results.flag('help') || results.command == null) {
    _printUsage(out, parser);
    return exitCodeSuccess;
  }

  final dataDir = results.option('data-dir') ?? defaultDataDirectory;
  final repository = FileInventoryRepository(dataDirectory: dataDir);
  final command = results.command;

  if (command == null) {
    _printUsage(out, parser);
    return exitCodeSuccess;
  }

  try {
    switch (command.name) {
      case 'list':
        return await _handleListCommand(repository, command, out, err);
      case 'stats':
        return await _handleStatsCommand(repository, out);
      case 'import':
        return await _handleImportCommand(repository, command, out, err);
      case 'sync':
        return await _handleSyncCommand(
          repository,
          command,
          out,
          err,
          httpClient: httpClient,
        );
      default:
        err.writeln('Невідома команда: ${command.name}');
        _printUsage(err, parser);
        return exitCodeUsageError;
    }
  } on FileSystemException catch (e) {
    err.writeln('Помилка файлової системи: ${e.message} (${e.path ?? ''})');
    return exitCodeRuntimeError;
  } on FormatException catch (e) {
    err.writeln('Помилка формату даних: ${e.message}');
    return exitCodeRuntimeError;
  }
}

Future<int> _handleListCommand(
  FileInventoryRepository repository,
  ArgResults command,
  StringSink out,
  StringSink err,
) async {
  var items = await repository.ensureSeeded();
  final categoryArg = command.option('category');

  if (categoryArg != null && categoryArg.trim().isNotEmpty) {
    final category = ProductCategory.tryParse(categoryArg);
    if (category == null) {
      err.writeln('Невідома категорія: "$categoryArg"');
      return exitCodeUsageError;
    }
    items = items.where((item) => item.category == category).toList();
  }

  if (command.flag('low-stock')) {
    items = items.where((item) => item.isLowStock).toList();
  }

  out.writeln('Складські залишки (${items.length} поз.):');
  for (final item in items) {
    out.writeln(
      '  ${item.sku} | ${item.name} | ${item.category.label} | '
      '${item.quantity} шт. | ${item.price.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
    );
  }
  return exitCodeSuccess;
}

Future<int> _handleStatsCommand(
  FileInventoryRepository repository,
  StringSink out,
) async {
  final items = await repository.ensureSeeded();
  final totalUnits = items.fold<int>(0, (sum, item) => sum + item.quantity);
  final totalValue = items.fold<double>(
    0.0,
    (sum, item) => sum + item.totalValue,
  );
  final lowStockCount = items.where((item) => item.isLowStock).length;

  out
    ..writeln('=== Статистика складу (${repository.filePath}) ===')
    ..writeln('Позицій (SKU): ${items.length}')
    ..writeln('Загальна кількість одиниць: $totalUnits')
    ..writeln(
      'Загальна вартість: ${totalValue.toStringAsFixed(currencyDecimalPlaces)} $currencyLabel',
    )
    ..writeln('Позицій із низьким залишком: $lowStockCount');
  return exitCodeSuccess;
}

Future<int> _handleImportCommand(
  FileInventoryRepository repository,
  ArgResults command,
  StringSink out,
  StringSink err,
) async {
  final csvPath = command.option('file');
  if (csvPath == null || csvPath.trim().isEmpty) {
    err.writeln('Потрібно вказати шлях до CSV-файлу через --file <шлях>.');
    return exitCodeUsageError;
  }

  final report = await repository.importCsvStreaming(csvPath);
  for (final product in report.products) {
    await repository.upsert(product);
  }

  out.writeln(
    'Потоковий імпорт завершено: оброблено ${report.totalLines} рядків, '
    'додано ${report.importedCount}, пропущено ${report.skippedCount}.',
  );
  return exitCodeSuccess;
}

Future<int> _handleSyncCommand(
  FileInventoryRepository repository,
  ArgResults command,
  StringSink out,
  StringSink err, {
  http.Client? httpClient,
}) async {
  final limitRaw = command.option('limit') ?? '$defaultRemoteFetchLimit';
  final limit = int.tryParse(limitRaw);
  if (limit == null || limit <= 0) {
    err.writeln('Опція --limit має бути додатним цілим числом.');
    return exitCodeUsageError;
  }

  final client = ExternalCatalogClient(client: httpClient);
  try {
    final remoteProducts = await client.fetchRemoteProducts(limit: limit);
    await repository.ensureSeeded();
    for (final product in remoteProducts) {
      await repository.upsert(product);
    }
    out.writeln(
      'Синхронізовано ${remoteProducts.length} товарів із зовнішнього REST API '
      'до ${repository.filePath}.',
    );
    return exitCodeSuccess;
  } on NetworkUnavailableException catch (e) {
    err.writeln('[МЕРЕЖА] ${e.message}');
    return exitCodeRuntimeError;
  } on HttpStatusException catch (e) {
    err.writeln('[HTTP ${e.statusCode}] ${e.message}');
    return exitCodeRuntimeError;
  } on InvalidResponsePayloadException catch (e) {
    err.writeln('[JSON] ${e.message}');
    return exitCodeRuntimeError;
  } finally {
    client.close();
  }
}

void _printUsage(StringSink sink, ArgParser parser) {
  sink
    ..writeln(
      'Використання: store_inventory [глобальні опції] <команда> [опції]',
    )
    ..writeln('')
    ..writeln('Глобальні опції:')
    ..writeln(parser.usage)
    ..writeln('')
    ..writeln('Команди:')
    ..writeln(
      '  list     Вивести список товарів зі складу (підтримує --category, --low-stock)',
    )
    ..writeln('  stats    Вивести зведену статистику складу')
    ..writeln(
      '  import   Потоково імпортувати CSV-файл через openRead() (--file)',
    )
    ..writeln(
      '  sync     Завантажити додаткові товари з відкритого REST API (--limit)',
    );
}
