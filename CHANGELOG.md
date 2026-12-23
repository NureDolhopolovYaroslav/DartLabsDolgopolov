# Changelog

Усі значущі зміни наскрізного проєкту `store_inventory` (варіант 5: *Складські залишки крамниці*).

## 0.4.0 — Лабораторна робота 4
- Перебудовано проєкт за канонічною структурою пакета (`lib/store_inventory.dart` як фасад з `export`, реалізація у `lib/src/`, тонкі точки входу в `bin/`).
- Додано CLI-інтерфейс на `package:args` (команди `list`, `stats`, `import`, `sync`, опції `--data-dir`, `--category`, `--low-stock`, `--file`, `--limit`, `--help`).
- Додано файлове JSON-сховище (`FileInventoryRepository` із `p.join`) та потоковий імпорт великих CSV-файлів через `openRead()`.
- Додано ручні `toJson()` / `Product.fromJson()` із явними перевірками типів.
- Додано клієнт зовнішнього REST API (`ExternalCatalogClient`) на базі `http.Client` з обробкою 3 рівнів мережевих відмов.
- Реалізовано власний HTTP-сервіс на `shelf` + `shelf_router` (`GET /items`, `GET /items/<id>`, `POST /items`, `DELETE /items/<id>`, middleware журналювання, UTF-8).
- Додано 14 модульних тестів із підміною мережі (`MockClient`) та перевіркою HTTP-маршрутів.

## 0.3.0 — Лабораторна робота 3
- Додано асинхронне сховище `AsyncRepository<T>`, генератор `async*`, `StreamController`, трансформації потоків, обчислення в `Isolate.run` та 10 модульних тестів.

## 0.2.0 — Лабораторна робота 2
- Переведено модель на ООП: незмінний `Product` із первинним конструктором Dart 3.13, `sealed class StockStatus`, домішка `Auditable`, узагальнене сховище `Repository<T>`, перелічення `ProductCategory` та зіставлення зі зразком з `when`.

## 0.1.0 — Лабораторна робота 1
- Реалізовано функціональну обробку CSV-записів складу без класів: `parseInventoryLine`, `validateProduct`, конвеєри `Iterable`, групування, сортування, замикання, `RegExp` і звіт через `StringBuffer`.
