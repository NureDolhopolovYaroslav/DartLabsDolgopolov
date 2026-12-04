/// Асинхронний шар доступу до даних, потокова обробка подій і паралельні
/// обчислення в ізолятах (варіант 5, лабораторна робота 3).
library;

import 'dart:async';
import 'dart:isolate';

import 'package:store_inventory/models.dart';

export 'package:store_inventory/models.dart';

/// Стандартна імітована затримка операції сховища.
const Duration defaultIoDelay = Duration(milliseconds: 120);

/// Затримка еталонної операції для заміру послідовного та одночасного виконання.
const Duration benchmarkOperationDelay = Duration(milliseconds: 500);

/// Стандартний інтервал видачі елементів генератором `async*`.
const Duration defaultStreamInterval = Duration(milliseconds: 60);

/// Верхня межа підрахунку простих чисел для важкої перевірки контрольних сум.
const int defaultChecksumUpperBound = 350000;

/// Кількість паралельних пакетів обчислень у порівнянні головного ізоляту та `Isolate.run`.
const int parallelChecksumBatches = 4;

/// Глобальна змінна верхнього рівня для експерименту ізоляції пам'яті ізолятів.
int globalAuditCounter = 0;

/// Значення, яке ізолят намагатиметься записати в [globalAuditCounter].
const int isolateAttemptedCounterValue = 999;

/// Асинхронне сховище сутностей предметної області з імітацією затримок вводу-виводу.
class AsyncRepository<T extends Identifiable> {
  final Map<String, T> _items = <String, T>{};

  /// Затримка, що імітує звернення до зовнішнього сховища.
  final Duration simulatedDelay;

  /// Створює асинхронне сховище з необов'язковим початковим набором [initialItems].
  AsyncRepository({
    Iterable<T> initialItems = const [],
    this.simulatedDelay = defaultIoDelay,
  }) {
    for (final item in initialItems) {
      _items[item.id] = item;
    }
  }

  /// Асинхронно завантажує сутність за ідентифікатором [id] або повертає `null`.
  Future<T?> load(String id) async {
    await Future<void>.delayed(simulatedDelay);
    return _items[id];
  }

  /// Асинхронно завантажує сутність за [id] або кидає [StateError], якщо її немає.
  Future<T> loadOrThrow(String id) async {
    await Future<void>.delayed(simulatedDelay);
    final item = _items[id];
    if (item == null) {
      throw StateError('Сутність з id="$id" не знайдено у сховищі');
    }
    return item;
  }

  /// Асинхронно зберігає або оновлює сутність [item].
  Future<void> save(T item) async {
    await Future<void>.delayed(simulatedDelay);
    _items[item.id] = item;
  }

  /// Асинхронно видаляє сутність за [id] та повертає її або `null`.
  Future<T?> delete(String id) async {
    await Future<void>.delayed(simulatedDelay);
    return _items.remove(id);
  }

  /// Асинхронно повертає незмінний список усіх сутностей у сховищі.
  Future<List<T>> loadAll() async {
    await Future<void>.delayed(simulatedDelay);
    return List<T>.unmodifiable(_items.values);
  }

  /// Лінивий асинхронний генератор `async*`, що видає сутності по одній з інтервалом.
  ///
  /// Необов'язковий колбек [onStarted] викликається на самому початку тіла
  /// генератора для доведення того, що виконання не стартує до підписки.
  Stream<T> watchAll({
    Duration interval = defaultStreamInterval,
    void Function()? onStarted,
  }) async* {
    onStarted?.call();
    final snapshot = List<T>.of(_items.values);
    for (final item in snapshot) {
      await Future<void>.delayed(interval);
      yield item;
    }
  }
}

/// Результат порівняння послідовного та одночасного виконання трьох операцій.
typedef ConcurrencyBenchmarkResult = ({
  int sequentialMs,
  int concurrentMs,
  List<String> results,
});

/// Виконує імітовану асинхронну операцію перевірки постачальника [label].
Future<String> fetchSupplierAvailability(
  String label, {
  Duration delay = benchmarkOperationDelay,
  bool shouldFail = false,
}) async {
  await Future<void>.delayed(delay);
  if (shouldFail) {
    throw StateError('Збій опитування постачальника "$label"');
  }
  return 'OK:$label';
}

/// Заміряє час послідовного (`await` один за одним) та одночасного (`Future.wait`)
/// виконання трьох операцій тривалістю [delay] кожна.
Future<ConcurrencyBenchmarkResult> measureSequentialVsConcurrent({
  Duration delay = benchmarkOperationDelay,
}) async {
  final sequentialWatch = Stopwatch()..start();
  final s1 = await fetchSupplierAvailability('Постачальник-A', delay: delay);
  final s2 = await fetchSupplierAvailability('Постачальник-B', delay: delay);
  final s3 = await fetchSupplierAvailability('Постачальник-C', delay: delay);
  sequentialWatch.stop();

  final concurrentWatch = Stopwatch()..start();
  final concurrentResults = await Future.wait<String>([
    fetchSupplierAvailability('Постачальник-A', delay: delay),
    fetchSupplierAvailability('Постачальник-B', delay: delay),
    fetchSupplierAvailability('Постачальник-C', delay: delay),
  ]);
  concurrentWatch.stop();

  return (
    sequentialMs: sequentialWatch.elapsedMilliseconds,
    concurrentMs: concurrentWatch.elapsedMilliseconds,
    results: [s1, s2, s3, ...concurrentResults],
  );
}

/// Результат порівняння обробки часткової помилки через `Future.wait` та `.wait`.
typedef PartialFailureComparison = ({
  String futureWaitOutcome,
  int parallelWaitSuccessCount,
  int parallelWaitErrorCount,
  List<String?> parallelWaitValues,
  List<Object?> parallelWaitErrors,
});

/// Порівнює поведінку `Future.wait` та розширення `.wait` (`ParallelWaitError`),
/// коли одна з трьох одночасних операцій завершується помилкою.
Future<PartialFailureComparison> compareWaitErrorHandling({
  Duration delay = const Duration(milliseconds: 50),
}) async {
  String futureWaitOutcome = 'Успішно';
  try {
    await Future.wait<String>([
      fetchSupplierAvailability('A', delay: delay),
      fetchSupplierAvailability('B', delay: delay, shouldFail: true),
      fetchSupplierAvailability('C', delay: delay),
    ]);
  } on StateError catch (e) {
    futureWaitOutcome =
        'Перехоплено лише першу помилку: $e (успішні результати A і C втрачено)';
  }

  var successCount = 0;
  var errorCount = 0;
  var values = <String?>[];
  var errors = <Object?>[];

  try {
    await [
      fetchSupplierAvailability('A', delay: delay),
      fetchSupplierAvailability('B', delay: delay, shouldFail: true),
      fetchSupplierAvailability('C', delay: delay),
    ].wait;
  } on ParallelWaitError<List<String?>, List<AsyncError?>> catch (e) {
    values = e.values;
    errors = e.errors.map((err) => err?.error).toList();
    successCount = values.where((v) => v != null).length;
    errorCount = errors.where((err) => err != null).length;
  }

  return (
    futureWaitOutcome: futureWaitOutcome,
    parallelWaitSuccessCount: successCount,
    parallelWaitErrorCount: errorCount,
    parallelWaitValues: values,
    parallelWaitErrors: errors,
  );
}

/// Демонструє трансформацію потоку складських подій через `where`, `map`, `take`.
Stream<String> buildAlertFeed(
  Stream<InventoryEvent> source, {
  int maxAlerts = 3,
}) {
  return source
      .where(
        (event) =>
            event is LowStockWarningEvent || event is StockDispatchedEvent,
      )
      .map(
        (event) => switch (event) {
          LowStockWarningEvent(:final sku, :final remaining) =>
            '[ALERT] $sku: критичний залишок ($remaining шт.)',
          StockDispatchedEvent(:final sku, :final delta) =>
            '[DISPATCH] $sku: списано $delta шт.',
          StockReceivedEvent(:final sku, :final delta) =>
            '[RECEIVE] $sku: надійшло $delta шт.',
        },
      )
      .take(maxAlerts);
}

/// Створює потік із помилкою посередині для порівняння `await for` і `listen`.
Stream<String> createStreamWithMiddleError({
  Duration stepDelay = const Duration(milliseconds: 20),
}) async* {
  yield 'Подія 1: сканування EL-0012';
  await Future<void>.delayed(stepDelay);
  yield* Stream<String>.error(
    const FormatException('Пошкоджений штрихкод у середині потоку'),
  );
  await Future<void>.delayed(stepDelay);
  yield 'Подія 2: сканування FD-0201';
  await Future<void>.delayed(stepDelay);
  yield 'Подія 3: сканування ST-0419';
}

/// Важке синхронне обчислення: підрахунок суми простих чисел до [upperBound]
/// (імітація інтенсивної перевірки контрольних сум великої партії товарів).
int computeHeavyInventoryChecksum(int upperBound) {
  var sum = 0;
  for (var candidate = 2; candidate <= upperBound; candidate++) {
    var isPrime = true;
    for (var divisor = 2; divisor * divisor <= candidate; divisor++) {
      if (candidate % divisor == 0) {
        isPrime = false;
        break;
      }
    }
    if (isPrime) {
      sum += candidate;
    }
  }
  return sum;
}

/// Результат заміру важких обчислень у головному ізоляті vs у паралельних ізолятах.
typedef IsolateBenchmarkResult = ({
  int mainIsolateMs,
  int parallelIsolatesMs,
  int checksumValue,
});

/// Вимірює час виконання [batches] важких обчислень послідовно в головному
/// ізоляті та паралельно через `Isolate.run`.
Future<IsolateBenchmarkResult> benchmarkHeavyChecksum({
  int upperBound = defaultChecksumUpperBound,
  int batches = parallelChecksumBatches,
}) async {
  final mainWatch = Stopwatch()..start();
  var checksum = 0;
  for (var i = 0; i < batches; i++) {
    checksum = computeHeavyInventoryChecksum(upperBound);
  }
  mainWatch.stop();

  final isolateWatch = Stopwatch()..start();
  final isolateResults = await Future.wait<int>(
    List<Future<int>>.generate(
      batches,
      (_) => Isolate.run(() => computeHeavyInventoryChecksum(upperBound)),
    ),
  );
  isolateWatch.stop();

  return (
    mainIsolateMs: mainWatch.elapsedMilliseconds,
    parallelIsolatesMs: isolateWatch.elapsedMilliseconds,
    checksumValue: isolateResults.isNotEmpty ? isolateResults.first : checksum,
  );
}

/// Спроба змінити глобальну змінну [globalAuditCounter] усередині `Isolate.run`.
///
/// Повертає запис із значенням усередині дочірнього ізоляту та фактичним
/// значенням у головному ізоляті після завершення.
Future<({int valueInWorkerIsolate, int valueInMainIsolate})>
testGlobalMutationInIsolate() async {
  globalAuditCounter = 0;
  final workerValue = await Isolate.run(() {
    globalAuditCounter = isolateAttemptedCounterValue;
    return globalAuditCounter;
  });

  return (
    valueInWorkerIsolate: workerValue,
    valueInMainIsolate: globalAuditCounter,
  );
}
