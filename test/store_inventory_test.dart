import 'dart:async';

import 'package:store_inventory/store_inventory.dart';
import 'package:test/test.dart';

void main() {
  group('AsyncRepository — асинхронні операції та помилки', () {
    late AsyncRepository<Product> repo;
    final sampleProduct = Product(
      sku: 'EL-0777',
      name: 'Веб-камера HD',
      category: ProductCategory.electronics,
      quantity: 8,
      price: 1250.0,
      lastRestockedAt: DateTime(2026, 12, 20),
    );

    setUp(() {
      repo = AsyncRepository<Product>(
        initialItems: createSampleProducts(),
        simulatedDelay: const Duration(milliseconds: 10),
      );
    });

    test('save, load та delete коректно змінюють стан сховища', () async {
      await repo.save(sampleProduct);
      final loaded = await repo.load('EL-0777');
      expect(loaded, equals(sampleProduct));

      final deleted = await repo.delete('EL-0777');
      expect(deleted, equals(sampleProduct));
      expect(await repo.load('EL-0777'), isNull);
    });

    test('loadOrThrow кидає StateError для відсутнього артикула', () async {
      await expectLater(
        repo.loadOrThrow('ZZ-9999'),
        throwsA(isA<StateError>()),
      );
    });

    test('одночасне виконання суттєво швидше за послідовне', () async {
      final result = await measureSequentialVsConcurrent(
        delay: const Duration(milliseconds: 80),
      );
      expect(result.concurrentMs, lessThan(result.sequentialMs));
    });

    test('compareWaitErrorHandling зберігає часткові результати у ParallelWaitError', () async {
      final comparison = await compareWaitErrorHandling(
        delay: const Duration(milliseconds: 15),
      );
      expect(
        comparison.futureWaitOutcome,
        contains('Перехоплено лише першу помилку'),
      );
      expect(comparison.parallelWaitSuccessCount, equals(2));
      expect(comparison.parallelWaitErrorCount, equals(1));
      expect(comparison.parallelWaitValues[0], equals('OK:A'));
      expect(comparison.parallelWaitValues[1], isNull);
      expect(comparison.parallelWaitValues[2], equals('OK:C'));
    });
  });

  group('Потоки даних Stream та StreamController', () {
    test(
      'генератор watchAll є лінивим і видає товари в очікуваному порядку',
      () async {
        final repo = AsyncRepository<Product>(
          initialItems: createSampleProducts().take(3),
          simulatedDelay: const Duration(milliseconds: 5),
        );

        var started = false;
        final stream = repo.watchAll(
          interval: const Duration(milliseconds: 5),
          onStarted: () => started = true,
        );

        expect(started, isFalse);

        await expectLater(
          stream.map((p) => p.sku),
          emitsInOrder(['EL-0012', 'EL-0045', 'FD-0201', emitsDone]),
        );
        expect(started, isTrue);
      },
    );

    test('StreamController буферизує 3 події, додані до підписки', () async {
      final controller = StreamController<InventoryEvent>();
      final now = DateTime(2026, 12, 26);
      controller
        ..add(StockReceivedEvent(sku: 'EL-0012', occurredAt: now, delta: 5))
        ..add(StockDispatchedEvent(sku: 'EL-0045', occurredAt: now, delta: 1))
        ..add(
          LowStockWarningEvent(sku: 'EL-0045', occurredAt: now, remaining: 3),
        );
      final closeFuture = controller.close();

      await expectLater(
        controller.stream.map((e) => e.sku),
        emitsInOrder(['EL-0012', 'EL-0045', 'EL-0045', emitsDone]),
      );
      await closeFuture;
    });

    test('повторна підписка на одноразовий потік кидає StateError', () async {
      final controller = StreamController<int>();
      final sub = controller.stream.listen((_) {});
      expect(() => controller.stream.listen((_) {}), throwsStateError);
      await sub.cancel();
      await controller.close();
    });

    test(
      'buildAlertFeed фільтрує, трансформує та обмежує кількість подій',
      () async {
        final now = DateTime(2026, 12, 26);
        final source = Stream<InventoryEvent>.fromIterable([
          StockReceivedEvent(sku: 'EL-0012', occurredAt: now, delta: 10),
          StockDispatchedEvent(sku: 'EL-0045', occurredAt: now, delta: 2),
          LowStockWarningEvent(sku: 'ST-0419', occurredAt: now, remaining: 2),
          LowStockWarningEvent(sku: 'FD-0215', occurredAt: now, remaining: 1),
        ]);

        await expectLater(
          buildAlertFeed(source, maxAlerts: 2),
          emitsInOrder([
            '[DISPATCH] EL-0045: списано 2 шт.',
            '[ALERT] ST-0419: критичний залишок (2 шт.)',
            emitsDone,
          ]),
        );
      },
    );
  });

  group('Ізоляти (Isolate.run)', () {
    test(
      'зміна глобальної змінної в Isolate.run не впливає на головний ізолят',
      () async {
        final result = await testGlobalMutationInIsolate();
        expect(
          result.valueInWorkerIsolate,
          equals(isolateAttemptedCounterValue),
        );
        expect(result.valueInMainIsolate, equals(0));
      },
    );

    test(
      'computeHeavyInventoryChecksum повертає однаковий результат в ізоляті',
      () async {
        final bench = await benchmarkHeavyChecksum(
          upperBound: 50000,
          batches: 2,
        );
        expect(
          bench.checksumValue,
          equals(computeHeavyInventoryChecksum(50000)),
        );
      },
    );
  });
}
