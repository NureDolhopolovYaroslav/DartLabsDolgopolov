# store_inventory (ЛР 4)

Варіант 5 - складські залишки крамниці (CLI-утиліта, файли, REST API і HTTP-сервіс на `shelf`).  
Виконав: Долгополов Я. С., ПЗПІ-23-10.

## Як влаштований проєкт

У каталозі `bin/` лежать тільки точки входу: `bin/store_inventory.dart` (викликає `runCli` і виставляє `exitCode`) та `bin/server.dart` (запускає сервер `shelf`). Файл `lib/store_inventory.dart` є фасадом пакета з директивами `export`. Уся реалізація схована в `lib/src/`: `models.dart` (моделі й ручні `toJson`/`fromJson`), `storage.dart` (JSON-сховище і потокове `openRead`), `remote_client.dart` (HTTP-клієнт зовнішнього API), `cli.dart` (`args`), `server.dart` (`shelf` і `shelf_router`). У `test/store_inventory_test.dart` лежать 14 модульних тестів із `MockClient`.

Усю логіку тримаю в `lib/src/`, а не в `bin/`, бо код із `bin/` не можна імпортувати в тестах.

## Як запустити

Перевірки:
```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test
```

CLI:
```bash
dart run bin/store_inventory.dart --help
dart run bin/store_inventory.dart list
dart run bin/store_inventory.dart list --category electronics --low-stock
dart run bin/store_inventory.dart stats
dart run bin/store_inventory.dart sync --limit 3
```

Компіляція в `.exe`:
```bash
dart compile exe bin/store_inventory.dart -o build/store_inventory.exe
.\build\store_inventory.exe stats
```

HTTP-сервер (`http://127.0.0.1:8080`):
```bash
dart run bin/server.dart
```

Приклади запитів до сервера:
```bash
curl "http://127.0.0.1:8080/items"
curl "http://127.0.0.1:8080/items?category=electronics&lowStock=true"
curl "http://127.0.0.1:8080/items/EL-0045"
curl "http://127.0.0.1:8080/items/ZZ-9999"
curl -X POST "http://127.0.0.1:8080/items" -H "Content-Type: application/json" -d "{\"sku\":\"ST-0777\",\"name\":\"Ручка гелева\",\"category\":\"stationery\",\"quantity\":50,\"price\":28.5,\"lastRestockedAt\":\"2026-12-20T00:00:00Z\"}"
```

## Прийняті рішення

**Файли й JSON.** Шляхи будую через `p.join` (щоб не прив'язуватися до `\` на Windows). Для великих CSV зробив читання через `openRead().transform(utf8.decoder).transform(const LineSplitter())`, щоб не вантажити файл цілком у пам'ять. `toJson` / `fromJson` написав вручну з перевірками типів замість кодогенерації.

**Зовнішній REST API.** Використав відкритий `https://dummyjson.com/products` (ключ не потрібен). Запити йдуть через `http.Client`, який передається в конструктор (для підміни на `MockClient` у тестах) і закривається в `finally`. Окремо обробляю три рівні помилок: обрив мережі (`SocketException`/`ClientException`), статус не `2xx` і битий JSON (`FormatException`).

**HTTP-сервіс.** На `shelf` + `shelf_router` підняв `GET /items`, `GET /items/<id>` (200/404), `POST /items` (201/400), `DELETE /items/<id>`, middleware для логування запитів і заголовок `application/json; charset=utf-8`.

## Використання `!`, `late`, `dynamic`

Оператор `!` не використовується. Ключове слово `late` використано тільки в `test/store_inventory_test.dart` для змінних `tempDir`, `repository`, `logs`, `handler`, які ініціалізуються в `setUp()` (у робочому коді `lib/` і `bin/` його немає). Тип `dynamic` явно в коді не використовується: результат `jsonDecode` одразу кладу в `Object?` і перевіряю через `is`.

## Залежності з pub.dev

Пакет `test` виніс у `dev_dependencies` (разом із `lints`), бо в рантаймі готової програми тести не потрібні.

Пакет `path` (`dependencies`) використав для кросплатформних шляхів через `p.join` замість ручного склеювання рядків. Пакет `args` (`dependencies`) - для розбору команд, прапорців і автодовідки `--help` замість ручного парсингу `List<String>`.

Пакет `http` (`dependencies`) обрав для запитів через `http.Client` і готового `MockClient` у тестах (розглядав `dio` і `dart:io HttpClient`, але `http` простіший і офіційний). Пакети `shelf` і `shelf_router` (`dependencies`) використав для HTTP-сервера, middleware та маршрутизації (альтернатива - писати все вручну на `dart:io HttpServer` або брати важчий `dart_frog`).

Пакети `lints` і `test` (`dev_dependencies`) - офіційні пакети Dart для статичного аналізу і модульних тестів.
