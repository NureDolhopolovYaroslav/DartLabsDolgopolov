/// Публічний фасад пакета `store_inventory` (варіант 5, ЛР 4).
///
/// Експортує моделі предметної області, файлове сховище, HTTP-клієнт зовнішнього
/// REST API, CLI-інтерфейс та обробники HTTP-сервісу на базі `shelf`, приховуючи
/// внутрішню структуру каталогу `lib/src/`.
library;

export 'src/cli.dart';
export 'src/models.dart';
export 'src/remote_client.dart';
export 'src/server.dart';
export 'src/storage.dart';
