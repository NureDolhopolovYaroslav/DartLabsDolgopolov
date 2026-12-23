# store_inventory — Складські залишки крамниці (Лабораторна робота 4)

Завершальний етап наскрізного проєкту з дисципліни **«Програмування мовою Dart»**  
Варіант 5: **Складські залишки крамниці**.  
Виконав: ст. гр. ПЗПІ-23-10 Долгополов Я. С.

## Структура проєкту

```text
store_inventory/
  bin/
    store_inventory.dart   # Точка входу консольного застосунку (CLI)
    server.dart            # Точка входу HTTP-сервісу на shelf
  lib/
    store_inventory.dart   # Публічний фасад пакета (директиви export)
    src/
      models.dart          # Доменні моделі та ручні toJson / fromJson
      storage.dart         # JSON-сховище (p.join) та потоковий openRead()
      remote_client.dart   # REST API клієнт (http.Client) із 3 рівнями відмов
      cli.dart             # Розбір команд і опцій через package:args
      server.dart          # Маршрути shelf_router і middleware журналювання
  test/
    store_inventory_test.dart
  docs/
  analysis_options.yaml
  CHANGELOG.md
  pubspec.yaml
  README.md
```

## Інструкція запуску

### 1. Підготовка та перевірки якості
```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test
```

### 2. Запуск консольного застосунку (CLI)
```bash
dart run bin/store_inventory.dart --help
dart run bin/store_inventory.dart list
dart run bin/store_inventory.dart list --category electronics --low-stock
dart run bin/store_inventory.dart stats
dart run bin/store_inventory.dart sync --limit 3
```

### 3. Компіляція в нативний виконуваний файл (AOT)
```bash
dart compile exe bin/store_inventory.dart -o build/store_inventory.exe
./build/store_inventory.exe stats
```

### 4. Запуск HTTP-сервісу (`shelf`) та приклади запитів
```bash
dart run bin/server.dart
```

Приклади запитів (після запуску на `http://127.0.0.1:8080`):
```bash
# Отримання всіх товарів або з фільтрацією
curl "http://127.0.0.1:8080/items"
curl "http://127.0.0.1:8080/items?category=electronics&lowStock=true"

# Отримання за артикулом (200 OK / 404 Not Found)
curl "http://127.0.0.1:8080/items/EL-0045"
curl "http://127.0.0.1:8080/items/ZZ-9999"

# Створення нового товару (201 Created / 400 Bad Request)
curl -X POST "http://127.0.0.1:8080/items" \
  -H "Content-Type: application/json" \
  -d '{"sku":"ST-0777","name":"Ручка гелева","category":"stationery","quantity":50,"price":28.5,"lastRestockedAt":"2026-12-20T00:00:00Z"}'
```

## Обґрунтування прийнятих проєктних рішень

### 1. Канонічна структура пакета та розподіл `bin/` і `lib/`
- Усі модулі реалізації перенесено в `lib/src/`, а публічний контракт відкрито через єдиний фасад `lib/store_inventory.dart`.
- У каталозі `bin/` залишено виключно тонкі точки входу (`store_inventory.dart` і `server.dart`). Логіку заборонено тримати в `bin/`, бо файли звідти неможливо імпортувати в модульних тестах (`test/`).

### 2. Обґрунтування залежностей із `pub.dev`
Пакет `test` розміщено у `dev_dependencies`, оскільки він потрібен лише на етапі розробки й прогону тестів і не повинен потрапляти в залежності кінцевого застосунку або споживачів бібліотеки.

| Пакет | Розділ | Призначення | Розглянуті альтернативи | Чому обрано саме цей пакет |
|---|---|---|---|---|
| `path` (`^1.9.0`) | `dependencies` | Кросплатформна побудова шляхів (`p.join`) | Ручна конкатенація рядків з `/` або `\` | Офіційний пакет Dart; коректно обробляє роздільники Windows і POSIX |
| `args` (`^2.6.0`) | `dependencies` | Парсинг команд, опцій і генерація `--help` | Ручний перебір `List<String> arguments` | Офіційний пакет Dart із підтримкою підкоманд, прапорців та автогенерації довідки |
| `http` (`^1.2.2`) | `dependencies` | Клієнт REST API (`http.Client`) і `MockClient` для тестів | `dart:io` `HttpClient`, `dio` | Офіційний легкий пакет Dart із вбудованим `MockClient` для підміни мережі в тестах |
| `shelf` (`^1.4.2`) | `dependencies` | HTTP-сервер, `Pipeline` та `Middleware` журналювання | Низькорівневий `dart:io` `HttpServer`, `dart_frog` | Офіційний серверний стандарт екосистеми Dart, легко тестується без відкриття сокета |
| `shelf_router` (`^1.1.4`) | `dependencies` | Декларативна маршрутизація (`/items`, `/items/<id>`) | Ручний `switch` по `request.url.pathSegments` | Офіційне доповнення до `shelf` із чистим виділенням параметрів маршруту |
| `lints` (`^6.0.0`) | `dev_dependencies` | Статичний аналіз (`package:lints/recommended.yaml`) | `very_good_analysis` | Офіційний стандарт команди Dart, вимога п. 1.2 методичних вказівок |
| `test` (`^1.25.6`) | `dev_dependencies` | Модульне тестування (`group`, `setUp`, матчери) | Ручні перевірки `assert` | Офіційний тестовий фреймворк Dart; потрібен лише при розробці (`dev_dependencies`) |

### 3. Вживання оператора `!`, ключового слова `late` та типу `dynamic`
- **Оператор `!`:** у коді проєкту **не використовується (0 вживань)**.
- **Ключове слово `late`:** використовується **лише в тестах** (`test/store_inventory_test.dart`) для фікстур `tempDir`, `repository`, `logs`, `handler`, які ініціалізуються в `setUp()` перед кожним тестом. У робочому коді (`lib/`, `bin/`) `late` не застосовується.
- **Тип `dynamic`:** у сигнатурах і коді **не використовується (0 явних вживань)**. Результат `jsonDecode(...)` одразу приймається у змінну типу `Object?` із подальшими перевірками типів (`is Map<Object?, Object?>`, `is List<Object?>`, `is String`, `is int`, `is num`) у ручному `Product.fromJson`.
