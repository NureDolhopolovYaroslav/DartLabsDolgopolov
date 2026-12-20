/// HTTP-сервіс обліку складських залишків на базі `shelf` та `shelf_router`.
library;

import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'models.dart';
import 'storage.dart';

/// Заголовок відповіді JSON у кодуванні UTF-8.
const Map<String, String> jsonUtf8Headers = <String, String>{
  'content-type': 'application/json; charset=utf-8',
};

/// Проміжний обробник (Middleware) для журналювання кожного HTTP-запиту.
///
/// Фіксує HTTP-метод, шлях запиту, код відповіді та час обробки в мілісекундах.
Middleware requestLoggingMiddleware({void Function(String)? logSink}) {
  final writeLog = logSink ?? print;
  return (Handler innerHandler) {
    return (Request request) async {
      final watch = Stopwatch()..start();
      final response = await innerHandler(request);
      watch.stop();
      writeLog(
        '[HTTP] ${request.method} /${request.url.path} '
        '-> ${response.statusCode} (${watch.elapsedMilliseconds} ms)',
      );
      return response;
    };
  };
}

/// Створює маршрутизатор [Router] для REST API складських залишків.
///
/// Підтримувані маршрути:
/// - `GET /items` — список товарів із підтримкою фільтрації (`category`, `lowStock`, `search`);
/// - `GET /items/<id>` — отримання товару за артикулом або `404 Not Found`;
/// - `POST /items` — створення/оновлення товару або `400 Bad Request` на некоректне тіло;
/// - `DELETE /items/<id>` — видалення товару за артикулом або `404 Not Found`.
Router buildInventoryRouter(FileInventoryRepository repository) {
  final router = Router();

  router.get('/items', (Request request) async {
    var items = await repository.loadAll();

    final categoryParam = request.url.queryParameters['category'];
    if (categoryParam != null && categoryParam.trim().isNotEmpty) {
      final parsedCategory = ProductCategory.tryParse(categoryParam);
      if (parsedCategory == null) {
        return _jsonResponse(400, <String, Object?>{
          'error': 'Невідома категорія фільтрації: "$categoryParam"',
        });
      }
      items = items.where((item) => item.category == parsedCategory).toList();
    }

    final lowStockParam = request.url.queryParameters['lowStock'];
    if (lowStockParam?.toLowerCase() == 'true') {
      items = items.where((item) => item.isLowStock).toList();
    }

    final searchParam = request.url.queryParameters['search'];
    if (searchParam != null && searchParam.trim().isNotEmpty) {
      final query = searchParam.trim().toLowerCase();
      items = items
          .where(
            (item) =>
                item.name.toLowerCase().contains(query) ||
                item.sku.toLowerCase().contains(query),
          )
          .toList();
    }

    return _jsonResponse(200, <String, Object?>{
      'count': items.length,
      'items': items.map((item) => item.toJson()).toList(),
    });
  });

  router.get('/items/<id>', (Request request, String id) async {
    final item = await repository.findBySku(id);
    if (item == null) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Товар з артикулом "$id" не знайдено',
      });
    }
    return _jsonResponse(200, item.toJson());
  });

  router.post('/items', (Request request) async {
    final bodyText = await request.readAsString(utf8);
    if (bodyText.trim().isEmpty) {
      return _jsonResponse(400, const <String, Object?>{
        'error': 'Тіло запиту не може бути порожнім',
      });
    }

    try {
      final Object? decoded = jsonDecode(bodyText);
      if (decoded is! Map<Object?, Object?>) {
        return _jsonResponse(400, const <String, Object?>{
          'error': 'Тіло запиту має бути JSON-об\'єктом',
        });
      }

      final typedMap = decoded.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      final product = Product.fromJson(typedMap);
      await repository.upsert(product);
      return _jsonResponse(201, product.toJson());
    } on FormatException catch (e) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Некоректний JSON: ${e.message}',
      });
    } on ArgumentError catch (e) {
      return _jsonResponse(400, <String, Object?>{
        'error': 'Помилка валідації: ${e.message}',
      });
    }
  });

  router.delete('/items/<id>', (Request request, String id) async {
    final deleted = await repository.deleteBySku(id);
    if (!deleted) {
      return _jsonResponse(404, <String, Object?>{
        'error': 'Товар з артикулом "$id" не знайдено',
      });
    }
    return _jsonResponse(200, <String, Object?>{'deleted': id});
  });

  return router;
}

/// Збирає повний [Handler] HTTP-сервісу з проміжним обробником журналювання.
Handler buildInventoryHandler(
  FileInventoryRepository repository, {
  void Function(String)? logSink,
}) {
  final router = buildInventoryRouter(repository);
  return const Pipeline()
      .addMiddleware(requestLoggingMiddleware(logSink: logSink))
      .addHandler(router.call);
}

Response _jsonResponse(int statusCode, Object payload) {
  return Response(
    statusCode,
    body: jsonEncode(payload),
    headers: jsonUtf8Headers,
  );
}
