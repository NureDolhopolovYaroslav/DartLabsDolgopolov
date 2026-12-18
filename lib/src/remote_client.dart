/// HTTP-клієнт зовнішнього REST API з обробкою трьох рівнів мережевих відмов.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Адреса відкритого REST API (без API-ключа) для імпорту зовнішнього каталогу.
const String defaultRemoteApiBaseUrl = 'https://dummyjson.com';

/// Кількість зовнішніх товарів за замовчуванням для синхронізації.
const int defaultRemoteFetchLimit = 5;

/// Курс конвертації умовних цін зовнішнього каталогу в гривні.
const double usdToUahRate = 41.5;

/// Початковий числовий зсув для формування SKU зовнішніх позицій.
const int remoteSkuBaseOffset = 8000;

/// Мінімальний успішний код статусу HTTP (2xx).
const int httpOkMin = 200;

/// Максимальний успішний код статусу HTTP (2xx).
const int httpOkMax = 299;

/// Базовий виняток взаємодії із зовнішнім REST API.
sealed class RemoteCatalogException implements Exception {
  /// Опис помилки.
  final String message;

  /// Створює виняток зовнішнього каталогу.
  const RemoteCatalogException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

/// Рівень відмови 1: відсутність з'єднання або транспортний збій мережі
/// (`SocketException` / `http.ClientException`).
final class NetworkUnavailableException extends RemoteCatalogException {
  /// Першопричина збою.
  final Object cause;

  /// Створює виняток транспортного рівня.
  const NetworkUnavailableException(super.message, {required this.cause});
}

/// Рівень відмови 2: сервер повернув код статусу HTTP, відмінний від 2xx.
final class HttpStatusException extends RemoteCatalogException {
  /// Отриманий HTTP статус-код.
  final int statusCode;

  /// Створює виняток неуспішного HTTP-статусу.
  const HttpStatusException(super.message, {required this.statusCode});
}

/// Рівень відмови 3: тіло відповіді не є валідним JSON або не відповідає схемі
/// (`FormatException` / `TypeError`).
final class InvalidResponsePayloadException extends RemoteCatalogException {
  /// Першопричина помилки розбору.
  final Object cause;

  /// Створює виняток пошкодженого тіла відповіді.
  const InvalidResponsePayloadException(super.message, {required this.cause});
}

/// Клієнт отримання зовнішніх товарів за протоколом HTTP через [http.Client].
///
/// Підтримує ін'єкцію [http.Client] для легкої підміни мережі в модульних тестах.
class ExternalCatalogClient {
  final http.Client _client;
  final bool _ownsClient;

  /// Базовий URL зовнішнього REST API.
  final String baseUrl;

  /// Створює клієнт зовнішнього каталогу.
  ///
  /// Якщо [client] не передано, створюється власний [http.Client], який
  /// необхідно закрити методом [close] у блоці `finally`.
  ExternalCatalogClient({
    http.Client? client,
    this.baseUrl = defaultRemoteApiBaseUrl,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  /// Завантажує до [limit] товарів із відкритого REST API та перетворює їх
  /// у доменні моделі [Product].
  Future<List<Product>> fetchRemoteProducts({
    int limit = defaultRemoteFetchLimit,
    DateTime? timestamp,
  }) async {
    final uri = Uri.parse('$baseUrl/products?limit=$limit');
    final http.Response response;

    // Рівень відмови 1: транспортна помилка / відсутність з'єднання.
    try {
      response = await _client.get(
        uri,
        headers: const <String, String>{'accept': 'application/json'},
      );
    } on SocketException catch (e) {
      throw NetworkUnavailableException(
        'Немає з\'єднання з сервером $uri: ${e.message}',
        cause: e,
      );
    } on http.ClientException catch (e) {
      throw NetworkUnavailableException(
        'Помилка HTTP-клієнта під час звернення до $uri: ${e.message}',
        cause: e,
      );
    }

    // Рівень відмови 2: код відповіді відмінний від 2xx.
    if (response.statusCode < httpOkMin || response.statusCode > httpOkMax) {
      throw HttpStatusException(
        'Сервер $uri повернув неуспішний статус ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }

    // Рівень відмови 3: некоректний JSON або структура відповіді.
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<Object?, Object?>) {
        throw const FormatException('Очікувався кореневий JSON-об\'єкт');
      }

      final rawProducts = decoded['products'];
      if (rawProducts is! List<Object?>) {
        throw const FormatException(
          'Поле "products" відсутнє або не є масивом',
        );
      }

      final effectiveDate = timestamp ?? DateTime.now().toUtc();
      final result = <Product>[];
      var index = 0;

      for (final rawItem in rawProducts) {
        if (rawItem is! Map<Object?, Object?>) {
          throw const FormatException(
            'Елемент каталогу має бути JSON-об\'єктом',
          );
        }
        final title = rawItem['title'];
        final categoryRaw = rawItem['category'];
        final priceRaw = rawItem['price'];
        final stockRaw = rawItem['stock'];

        if (title is! String || priceRaw is! num) {
          throw const FormatException(
            'Відсутні обов\'язкові поля "title" або "price" у відповіді API',
          );
        }

        final category = _mapExternalCategory(
          categoryRaw is String ? categoryRaw : '',
        );
        final skuNumber = (remoteSkuBaseOffset + index).toString().padLeft(
          4,
          '0',
        );
        final quantity = stockRaw is int
            ? stockRaw.clamp(minQuantity, maxQuantity)
            : 10;
        final priceUah = double.parse(
          (priceRaw.toDouble() * usdToUahRate).toStringAsFixed(2),
        ).clamp(minPrice, maxPrice);

        result.add(
          Product(
            sku: '${category.skuPrefix}-$skuNumber',
            name: title.trim(),
            category: category,
            quantity: quantity,
            price: priceUah,
            lastRestockedAt: effectiveDate,
          ),
        );
        index++;
      }

      return result;
    } on FormatException catch (e) {
      throw InvalidResponsePayloadException(
        'Некоректне тіло JSON-відповіді: ${e.message}',
        cause: e,
      );
    } on ArgumentError catch (e) {
      throw InvalidResponsePayloadException(
        'Зовнішній товар не пройшов доменну валідацію: ${e.message}',
        cause: e,
      );
    }
  }

  /// Закриває внутрішній [http.Client], якщо він був створений цим екземпляром.
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  ProductCategory _mapExternalCategory(String externalCategory) {
    final normalized = externalCategory.toLowerCase();
    if (normalized.contains('grocer') || normalized.contains('food')) {
      return ProductCategory.groceries;
    }
    if (normalized.contains('beauty') ||
        normalized.contains('fragrance') ||
        normalized.contains('skin')) {
      return ProductCategory.householdChemicals;
    }
    if (normalized.contains('laptop') ||
        normalized.contains('smart') ||
        normalized.contains('electr')) {
      return ProductCategory.electronics;
    }
    return ProductCategory.stationery;
  }
}
