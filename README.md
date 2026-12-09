# store_inventory (ЛР 3)

Варіант 5 - складські залишки крамниці (асинхронна обробка, потоки та ізоляти).  
Виконав: Долгополов Я. С., ПЗПІ-23-10.

## Як запустити

```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test
dart run
```

## Прийняті рішення

**Структура.** Виніс моделі й події (`Product`, `InventoryEvent`) у `lib/models.dart`, а асинхронне сховище, потоки та ізоляти - у `lib/store_inventory.dart` (з реекспортом моделей). У `bin/store_inventory.dart` залишив демонстрацію всіх сценаріїв і замірів.

**Асинхронні лінти.** В `analysis_options.yaml` додав `unawaited_futures` і `discarded_futures`. Під час написання `discarded_futures` одразу зловив незавейтений `Future` у функції `createStreamWithMiddleError` - переписав її на `async*` із `yield* Stream.error(...)`. У демонстрації ефекту «забутого `await`» у `bin/` використав `unawaited(...)` із `dart:async`, щоб `dart analyze` залишався чистим.

**`Future.wait` vs `.wait`.** Три операції по 500 мс послідовно займають ~1520 мс, а одночасно через `Future.wait` - ~515 мс (очікування накладаються). Якщо одна з операцій падає, `Future.wait` віддає лише першу помилку і губить успішні результати, а `[...].wait` кидає `ParallelWaitError`, де збережені і `values`, і `errors`.

**Потоки `Stream`.** `AsyncRepository.watchAll()` зробив через `async*`, бо генератор лінивий і не стартує до підписки. У `StreamController<InventoryEvent>` три події, додані до підписки, не губляться завдяки буферу одноразового контролера. Кожен `listen()` зберігаю у змінну `StreamSubscription` і явно скасовую через `cancel()`.

**`Isolate.run`.** Важкий підрахунок контрольних сум виніс в ізоляти: на 4 пакетах час впав приблизно вдвічі (~99 мс -> ~51 мс), бо обчислення пішли паралельно на кількох ядрах. Спроба змінити `globalAuditCounter` у дочірньому ізоляті не зачіпає головний (999 проти 0), бо пам'ять ізольована.

## Використання `!`, `late`, `dynamic`

Оператор `!` і тип `dynamic` не використовуються. Ключове слово `late` є 1 раз у `test/store_inventory_test.dart` (`late AsyncRepository<Product> repo;`), бо змінна створюється заново в `setUp()` перед кожним тестом. У `lib/` і `bin/` його немає.

## Залежності з pub.dev

У `dependencies` сторонніх пакетів немає (усе зроблено на `dart:async` і `dart:isolate`).

Пакет `lints` (`dev_dependencies`) підключив для набору правил `recommended` (альтернатива - `very_good_analysis`). Пакет `test` (`dev_dependencies`) потрібен для обов'язкових модульних тестів ЛР 3 з `group`, `setUp`, `expectLater` (альтернативи не розглядав, це офіційний пакет Dart).
