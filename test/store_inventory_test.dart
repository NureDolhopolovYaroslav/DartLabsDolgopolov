import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:store_inventory/store_inventory.dart';
import 'package:test/test.dart';

void main() {
  group('Серіалізація та десеріалізація JSON (Product)', () {
    test('toJson і Product.fromJson виконують точний round-trip', () {
      final original = Product(
        sku: 'EL-0045',
        name: 'Клавіатура механічна',
        category: ProductCategory.electronics,
        quantity: 4,
        price: 2850.50,
        lastRestockedAt: DateTime.utc(2026, 11, 28),
      );

      final encoded = jsonEncode(original.toJson());
      final decodedMap = (jsonDecode(encoded) as Map<Object?, Object?>).map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final restored = Product.fromJson(decodedMap);

      expect(restored, equals(original));
      expect(restored.price, closeTo(2850.50, 0.0001));
    });

    test(
      'Product.fromJson кидає FormatException при некоректних типах полів',
      () {
        expect(
          () => Product.fromJson(<String, Object?>{
            'sku': 'EL-0012',
            'name': 'Товар',
            'category': 'electronics',
            'quantity': 'не-число',
            'price': 100.0,
            'lastRestockedAt': '2026-12-01T00:00:00Z',
          }),
          throwsFormatException,
        );
      },
    );
  });

  group('Файлове сховище та потоковий імпорт (FileInventoryRepository)', () {
    late Directory tempDir;
    late FileInventoryRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('store_inventory_test_');
      repository = FileInventoryRepository(dataDirectory: tempDir.path);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'saveAll, loadAll, upsert і deleteBySku працюють із JSON-файлом',
      () async {
        final seed = defaultSeedProducts();
        await repository.saveAll(seed);

        final loaded = await repository.loadAll();
        expect(loaded.length, equals(seed.length));
        expect(await repository.findBySku('EL-0045'), isNotNull);

        final deleted = await repository.deleteBySku('EL-0045');
        expect(deleted, isTrue);
        expect(await repository.findBySku('EL-0045'), isNull);
      },
    );

    test(
      'importCsvStreaming читає файл через openRead() і пропускає биті рядки',
      () async {
        final csvPath = p.join(tempDir.path, 'bulk.csv');
        await File(csvPath).writeAsString(
          [
            '# Коментар',
            'EL-1001;Монітор 24";Електроніка;7;6200.00;2026-12-10',
            'FD-1002;Сік яблучний;Продукти;30;65.50;2026-12-12',
            'BROKEN;Неповний рядок;Продукти',
          ].join('\n'),
          encoding: utf8,
        );

        final result = await repository.importCsvStreaming(csvPath);
        expect(result.totalLines, equals(3));
        expect(result.importedCount, equals(2));
        expect(result.skippedCount, equals(1));
        expect(result.products.first.sku, equals('EL-1001'));
      },
    );
  });

  group('HTTP-клієнт зовнішнього REST API з підміною мережі (MockClient)', () {
    test('успішно завантажує та перетворює товари з REST API', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode(<String, Object?>{
            'products': [
              <String, Object?>{
                'title': 'Wireless Mouse',
                'category': 'electronics',
                'price': 25.0,
                'stock': 14,
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final apiClient = ExternalCatalogClient(client: mockClient);
      final products = await apiClient.fetchRemoteProducts(
        limit: 1,
        timestamp: DateTime.utc(2026, 12, 26),
      );

      expect(products.length, equals(1));
      expect(products.first.name, equals('Wireless Mouse'));
      expect(products.first.category, equals(ProductCategory.electronics));
      expect(products.first.price, closeTo(25.0 * usdToUahRate, 0.01));
    });

    test(
      'рівень відмови 1: обробляє відсутність з\'єднання (ClientException)',
      () async {
        final mockClient = MockClient(
          (_) => throw http.ClientException('Connection refused'),
        );
        final apiClient = ExternalCatalogClient(client: mockClient);

        await expectLater(
          apiClient.fetchRemoteProducts(),
          throwsA(isA<NetworkUnavailableException>()),
        );
      },
    );

    test('рівень відмови 2: обробляє HTTP-статус, відмінний від 2xx', () async {
      final mockClient = MockClient((_) async => http.Response('Error', 503));
      final apiClient = ExternalCatalogClient(client: mockClient);

      await expectLater(
        apiClient.fetchRemoteProducts(),
        throwsA(
          isA<HttpStatusException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
    });

    test(
      'рівень відмови 3: обробляє пошкоджений JSON (FormatException)',
      () async {
        final mockClient = MockClient(
          (_) async => http.Response('{not-valid-json', 200),
        );
        final apiClient = ExternalCatalogClient(client: mockClient);

        await expectLater(
          apiClient.fetchRemoteProducts(),
          throwsA(isA<InvalidResponsePayloadException>()),
        );
      },
    );
  });

  group('Розбір аргументів CLI (package:args)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('store_cli_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('прапорець --help виводить довідку та повертає код 0', () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runCli(['--help'], outSink: out, errSink: err);

      expect(code, equals(exitCodeSuccess));
      expect(out.toString(), contains('Команди:'));
      expect(err.toString(), isEmpty);
    });

    test(
      'команда list із --category та --low-stock фільтрує результати',
      () async {
        final out = StringBuffer();
        final err = StringBuffer();
        final code = await runCli(
          [
            '--data-dir',
            tempDir.path,
            'list',
            '--category',
            'electronics',
            '--low-stock',
          ],
          outSink: out,
          errSink: err,
        );

        expect(code, equals(exitCodeSuccess));
        expect(out.toString(), contains('EL-0045'));
        expect(out.toString(), isNot(contains('EL-0012')));
      },
    );

    test('невідома опція пише помилку в stderr і повертає код 64', () async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runCli(['--unknown-flag'], outSink: out, errSink: err);

      expect(code, equals(exitCodeUsageError));
      expect(err.toString(), contains('Помилка аргументів'));
    });
  });

  group('HTTP-сервіс на базі shelf та shelf_router', () {
    late Directory tempDir;
    late FileInventoryRepository repository;
    late List<String> logs;
    late Handler handler;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('store_shelf_test_');
      repository = FileInventoryRepository(dataDirectory: tempDir.path);
      await repository.ensureSeeded();
      logs = <String>[];
      handler = buildInventoryHandler(repository, logSink: logs.add);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'GET /items з фільтром category повертає 200 UTF-8 JSON і пише лог',
      () async {
        final response = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost/items?category=electronics'),
          ),
        );

        expect(response.statusCode, equals(200));
        expect(
          response.headers['content-type'],
          equals('application/json; charset=utf-8'),
        );
        final body =
            jsonDecode(await response.readAsString()) as Map<Object?, Object?>;
        expect(body['count'], equals(2));
        expect(logs.single, contains('GET /items -> 200'));
      },
    );

    test(
      'GET /items/<id> повертає 200 для наявного товару і 404 для відсутнього',
      () async {
        final foundResp = await handler(
          Request('GET', Uri.parse('http://localhost/items/EL-0045')),
        );
        expect(foundResp.statusCode, equals(200));
        expect(
          await foundResp.readAsString(),
          contains('Клавіатура механічна'),
        );

        final notFoundResp = await handler(
          Request('GET', Uri.parse('http://localhost/items/ZZ-9999')),
        );
        expect(notFoundResp.statusCode, equals(404));
      },
    );

    test(
      'POST /items створює товар (201) та відхиляє некоректне тіло (400)',
      () async {
        final validPayload = jsonEncode(<String, Object?>{
          'sku': 'ST-0777',
          'name': 'Ручка гелева синя',
          'category': 'stationery',
          'quantity': 50,
          'price': 28.50,
          'lastRestockedAt': '2026-12-20T00:00:00.000Z',
        });

        final createdResp = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/items'),
            body: validPayload,
            headers: jsonUtf8Headers,
          ),
        );
        expect(createdResp.statusCode, equals(201));
        expect(await repository.findBySku('ST-0777'), isNotNull);

        final badResp = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/items'),
            body: '{"sku":"BAD","quantity":"abc"}',
            headers: jsonUtf8Headers,
          ),
        );
        expect(badResp.statusCode, equals(400));
      },
    );
  });
}
