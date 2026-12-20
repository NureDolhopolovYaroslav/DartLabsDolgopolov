import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:store_inventory/store_inventory.dart';

/// Порт HTTP-сервісу за замовчуванням.
const int defaultServerPort = 8080;

/// Точка входу HTTP-сервісу складських залишків на базі пакета `shelf`.
Future<void> main(List<String> arguments) async {
  final port =
      int.tryParse(Platform.environment['PORT'] ?? '') ?? defaultServerPort;
  final dataDir = Platform.environment['DATA_DIR'] ?? defaultDataDirectory;

  final repository = FileInventoryRepository(dataDirectory: dataDir);
  await repository.ensureSeeded();

  final handler = buildInventoryHandler(repository);
  final server = await shelf_io.serve(
    handler,
    InternetAddress.loopbackIPv4,
    port,
  );
  print(
    'HTTP-сервіс store_inventory запущено на '
    'http://${server.address.host}:${server.port}',
  );
}
