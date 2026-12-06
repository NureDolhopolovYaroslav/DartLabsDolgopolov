import 'dart:async';

import 'package:store_inventory/store_inventory.dart';

/// Точка входу демонстраційної програми лабораторної роботи 3.
Future<void> main() async {
  print('=== ЛАБОРАТОРНА РОБОТА 3: ASYNC / STREAM / ISOLATE ===\n');

  final repo = AsyncRepository<Product>(initialItems: createSampleProducts());

  // 1. Операції асинхронного сховища (load, save, delete)
  print('--- 1. AsyncRepository: load / save / delete ---');
  final newItem = Product(
    sku: 'FD-0991',
    name: 'Мед липовий 300г',
    category: ProductCategory.groceries,
    quantity: 11,
    price: 260.0,
    lastRestockedAt: DateTime(2026, 12, 22),
  );
  await repo.save(newItem);
  final loaded = await repo.load('FD-0991');
  print('Збережено та завантажено: $loaded');
  final removed = await repo.delete('FD-0991');
  print('Видалено: $removed\n');

  // 2. Демонстрація ефекту «забутий await» (обгорнуто в unawaited для чистого lint)
  print('--- 2. Ефект «забутий await» ---');
  final orderLog = <String>[];
  Future<void> delayedWrite() async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    orderLog.add('2) Асинхронний запис завершився');
  }

  orderLog.add('1) Виклик без await');
  unawaited(delayedWrite());
  orderLog.add('3) Код після виклику виконався РАНІШЕ за завершення запису!');
  await Future<void>.delayed(const Duration(milliseconds: 120));
  for (final line in orderLog) {
    print('  $line');
  }
  print('');

  // 3. Замір Stopwatch: послідовно vs Future.wait (3 х 500 мс)
  print(
    '--- 3. Stopwatch: послідовно vs Future.wait (3 операції по 500 мс) ---',
  );
  final bench = await measureSequentialVsConcurrent();
  print('  Послідовно (3x await):     ${bench.sequentialMs} мс');
  print('  Одночасно (Future.wait):   ${bench.concurrentMs} мс\n');

  // 4. Обробка помилки в 1 з 3 операцій: Future.wait vs .wait (ParallelWaitError)
  print('--- 4. Future.wait vs .wait (ParallelWaitError) ---');
  final errComparison = await compareWaitErrorHandling();
  print('  Future.wait -> ${errComparison.futureWaitOutcome}');
  print(
    '  .wait (ParallelWaitError) -> успішних: ${errComparison.parallelWaitSuccessCount}, '
    'помилок: ${errComparison.parallelWaitErrorCount}',
  );
  print('    values: ${errComparison.parallelWaitValues}');
  print('    errors: ${errComparison.parallelWaitErrors}\n');

  // 5. Неспіймана асинхронна помилка без await (демонстрація в runZonedGuarded)
  print('--- 5. Чому try/catch без await не ловить асинхронну помилку ---');
  final zoneCompleter = Completer<void>();
  runZonedGuarded(
    () {
      try {
        unawaited(
          Future<void>.delayed(
            const Duration(milliseconds: 20),
            () => throw StateError('Асинхронний збій без await'),
          ),
        );
        print('  try-блок завершився синхронно без винятку!');
      } catch (e) {
        print('  Спіймано в try/catch: $e');
      }
    },
    (error, _) {
      print('  Помилку НЕ спіймав try/catch, її перехопила зона: $error\n');
      if (!zoneCompleter.isCompleted) {
        zoneCompleter.complete();
      }
    },
  );
  await zoneCompleter.future;

  // 6. Доказ лінивості генератора async* і споживання через await for
  print('--- 6. Генератор async* і доказ лінивості ---');
  var generatorStarted = false;
  final productStream = repo.watchAll(
    interval: const Duration(milliseconds: 30),
    onStarted: () {
      generatorStarted = true;
      print('  [async*] Тіло генератора запустилося!');
    },
  );
  print(
    '  Stream створено. generatorStarted = $generatorStarted (до підписки)',
  );
  await Future<void>.delayed(const Duration(milliseconds: 50));
  print('  Минуло 50 мс без підписки. generatorStarted = $generatorStarted');
  await for (final product in productStream) {
    print('  [await for] Отримано: ${product.sku} (${product.name})');
  }
  print('');

  // 7. StreamController: 3 події ДО підписки + listen() + явне cancel()
  print(
    '--- 7. StreamController (буферизація 3 подій до підписки) та listen/cancel ---',
  );
  final eventController = StreamController<InventoryEvent>();
  final now = DateTime(2026, 12, 26);
  eventController
    ..add(StockReceivedEvent(sku: 'EL-0012', occurredAt: now, delta: 10))
    ..add(StockDispatchedEvent(sku: 'EL-0045', occurredAt: now, delta: 2))
    ..add(LowStockWarningEvent(sku: 'EL-0045', occurredAt: now, remaining: 2));
  print('  Додано 3 події ДО підписки (буферизовано в контролері).');

  final receivedEvents = <InventoryEvent>[];
  final listenDone = Completer<void>();
  final StreamSubscription<InventoryEvent> sub = eventController.stream.listen((
    event,
  ) {
    receivedEvents.add(event);
    print('  [listen] Отримано подію #${receivedEvents.length}: $event');
    if (receivedEvents.length == 3 && !listenDone.isCompleted) {
      listenDone.complete();
    }
  });
  await listenDone.future;
  await sub.cancel();
  await eventController.close();
  print('  Підписку явно скасовано (sub.cancel()) і контролер закрито.\n');

  // 8. Помилка в середині потоку: await for vs listen(cancelOnError: false)
  print(
    '--- 8. Помилка в середині потоку: await for vs cancelOnError: false ---',
  );
  try {
    await for (final item in createStreamWithMiddleError()) {
      print('  [await for] $item');
    }
  } on FormatException catch (e) {
    print('  [await for] Перервано помилкою: ${e.message}');
  }

  final listenErrorDone = Completer<void>();
  final StreamSubscription<String> errSub = createStreamWithMiddleError()
      .listen(
        (item) => print('  [listen cancelOnError:false] $item'),
        onError: (Object err) => print(
          '  [listen cancelOnError:false] Помилка (потік триває!): $err',
        ),
        onDone: () {
          if (!listenErrorDone.isCompleted) {
            listenErrorDone.complete();
          }
        },
        cancelOnError: false,
      );
  await listenErrorDone.future;
  await errSub.cancel();
  print('');

  // 9. Одноразова підписка vs широкомовний потік (broadcast)
  print('--- 9. Потік одноразової підписки vs широкомовний (broadcast) ---');
  final singleController = StreamController<int>();
  final singleSub1 = singleController.stream.listen((_) {});
  try {
    final singleSub2 = singleController.stream.listen((_) {});
    await singleSub2.cancel();
  } on StateError catch (e) {
    print('  Повторна підписка на single-subscription -> StateError: $e');
  }
  await singleSub1.cancel();
  await singleController.close();

  final broadcastController = StreamController<String>.broadcast();
  final bSub1 = broadcastController.stream.listen(
    (msg) => print('  [Broadcast Listener 1] $msg'),
  );
  final bSub2 = broadcastController.stream.listen(
    (msg) => print('  [Broadcast Listener 2] $msg'),
  );
  broadcastController.add('Оновлення прайс-листа');
  await Future<void>.delayed(const Duration(milliseconds: 20));
  await bSub1.cancel();
  await bSub2.cancel();
  await broadcastController.close();
  print('');

  // 10. Конвеєр трансформації потоку (where -> map -> take)
  print('--- 10. Конвеєр трансформації потоку (where -> map -> take) ---');
  final rawEvents = Stream<InventoryEvent>.fromIterable([
    StockReceivedEvent(sku: 'EL-0012', occurredAt: now, delta: 20),
    StockDispatchedEvent(sku: 'EL-0045', occurredAt: now, delta: 3),
    LowStockWarningEvent(sku: 'EL-0045', occurredAt: now, remaining: 1),
    LowStockWarningEvent(sku: 'ST-0419', occurredAt: now, remaining: 2),
    StockDispatchedEvent(sku: 'FD-0201', occurredAt: now, delta: 5),
  ]);
  await for (final alert in buildAlertFeed(rawEvents, maxAlerts: 3)) {
    print('  $alert');
  }
  print('');

  // 11. Важке обчислення в Isolate.run: замір часу + ізоляція глобальної змінної
  print('--- 11. Isolate.run: замір продуктивності та ізоляція пам\'яті ---');
  final isoBench = await benchmarkHeavyChecksum();
  print(
    '  Головний ізолят ($parallelChecksumBatches пакети послідовно): '
    '${isoBench.mainIsolateMs} мс',
  );
  print(
    '  Isolate.run ($parallelChecksumBatches пакети паралельно):     '
    '${isoBench.parallelIsolatesMs} мс',
  );
  print('  Контрольна сума: ${isoBench.checksumValue}');

  final mutation = await testGlobalMutationInIsolate();
  print(
    '  globalAuditCounter у дочірньому ізоляті: ${mutation.valueInWorkerIsolate}',
  );
  print(
    '  globalAuditCounter у головному ізоляті:  ${mutation.valueInMainIsolate} '
    '(пам\'ять ізольована!)',
  );
}
