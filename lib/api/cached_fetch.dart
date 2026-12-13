import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'http_cache_version.dart';
import '../utils/diagnostic_flags.dart';

/// Within a generation: cache first, stale-while-revalidate.
/// After app/server updates: network first, retaining saved readings offline.
/// A null TTL keeps a valid entry until the generation changes.
Future<http.Response> cachedFetch(
  String key,
  Future<http.Response> Function() fetcher, {
  Duration? ttl = const Duration(hours: 6),
  bool Function(String body)? isCacheable,
  bool keepSavedOnInvalidResponse = false,
  bool serverVersionOnly = false,
  HttpCacheVersions? versions,
}) async {
  if (networkDiagnosticsEnabled &&
      bypassHttpCacheForDiagnostics &&
      versions == null) {
    return fetcher();
  }
  final revision = versions ?? httpCacheVersions;
  await revision.check();
  String currentGeneration() =>
      serverVersionOnly ? revision.serverGeneration : revision.generation;
  final generation = currentGeneration();
  var entry = await _readCache(key);
  if (entry != null && !isResponseCacheable(_response(entry), isCacheable)) {
    entry = null;
  }
  if (entry != null) {
    if (!revision.serverReachable) return _response(entry);
    if (entry.generation == generation) {
      if (ttl != null && DateTime.now().difference(entry.cachedAt) >= ttl) {
        unawaited(
          _revalidate(key, fetcher, isCacheable, currentGeneration, generation),
        );
      }
      return _response(entry);
    }
  }
  try {
    final response = await fetcher();
    if (entry != null && response.statusCode >= 500) return _response(entry);
    if (isResponseCacheable(response, isCacheable)) {
      await _writeCache(key, response.body, currentGeneration, generation);
    } else if (entry != null && keepSavedOnInvalidResponse) {
      return _response(entry);
    }
    return response;
  } catch (_) {
    if (entry != null) return _response(entry);
    rethrow;
  }
}

http.Response _response(_CacheEntry entry) => http.Response(
  entry.body,
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Стоит ли класть этот ответ на диск.
///
/// Кода 200 недостаточно, и это выяснилось дорого. Веб убрал прежнюю модель
/// Библии, и `/api/v1/texts/{id}` на исчезнувший текст стал отвечать не `404`, а
/// `200` с пустым телом. Пустое тело не разбирается, страница показывает ошибку —
/// и эта ошибка ложилась в кэш на весь TTL, то есть поломка одного запроса
/// продлевалась на сутки для всех последующих.
///
/// Поэтому у вызывающего есть право сказать, что считать годным ответом:
/// [isCacheable] получает тело и решает. Не передали — как раньше, годен всякий
/// ответ с кодом 200. Цена проверки — одна лишняя десериализация на первую
/// загрузку; выигрыш — не показывать закэшированную поломку до конца TTL.
bool isResponseCacheable(
  http.Response response,
  bool Function(String body)? isCacheable,
) {
  if (response.statusCode != 200) return false;
  if (isCacheable == null) return true;
  try {
    return isCacheable(response.body);
  } catch (_) {
    // Проверка сама не разобрала тело — значит класть его точно не стоит.
    return false;
  }
}

Future<void> _revalidate(
  String key,
  Future<http.Response> Function() fetcher,
  bool Function(String body)? isCacheable,
  String Function() currentGeneration,
  String generation,
) async {
  try {
    final response = await fetcher();
    if (isResponseCacheable(response, isCacheable)) {
      await _writeCache(key, response.body, currentGeneration, generation);
    }
  } catch (_) {
    // Offline or the server is unavailable — the caller already has cached data.
  }
}

class _CacheEntry {
  final DateTime cachedAt;
  final String body;

  final String? generation;

  _CacheEntry(this.cachedAt, this.body, this.generation);
}

Future<File> _cacheFile(String key) async {
  final baseDir = await getApplicationCacheDirectory();
  final dir = Directory('${baseDir.path}/http_cache');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return File('${dir.path}/${_sanitizeKey(key)}.json');
}

String _sanitizeKey(String key) {
  return key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}

Future<_CacheEntry?> _readCache(String key) async {
  try {
    final file = await _cacheFile(key);
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return _CacheEntry(
      DateTime.fromMillisecondsSinceEpoch(decoded['cachedAt']),
      decoded['body'],
      decoded['generation'] as String?,
    );
  } catch (_) {
    return null;
  }
}

Future<void> _writeCache(
  String key,
  String body,
  String Function() currentGeneration,
  String generation,
) async {
  try {
    final file = await _cacheFile(key);
    if (currentGeneration() != generation) return;
    await file.writeAsString(
      jsonEncode({
        'generation': generation,
        'cachedAt': DateTime.now().millisecondsSinceEpoch,
        'body': body,
      }),
    );
  } catch (_) {
    // Cache is best-effort — a failed write just means no speedup next time.
  }
}

/// Deletes every cached response. Used by the "reset cache" action in Settings.
Future<void> clearHttpCache({HttpCacheVersions? versions}) async {
  await (versions ?? httpCacheVersions).invalidateLocally();
  try {
    final baseDir = await getApplicationCacheDirectory();
    final dir = Directory('${baseDir.path}/http_cache');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {}
}

/// Read-only summary for the optional diagnostic build. Never returns content.
Future<Map<String, Object?>> inspectHttpCacheEntry(String key) async {
  final file = await _cacheFile(key);
  if (!await file.exists()) return {'exists': false};
  final entry = await _readCache(key);
  if (entry == null) return {'exists': true, 'readable': false};
  var jsonValid = false;
  try {
    jsonDecode(entry.body);
    jsonValid = true;
  } catch (_) {}
  return {
    'exists': true,
    'readable': true,
    'jsonValid': jsonValid,
    'bytes': utf8.encode(entry.body).length,
    'cachedAt': entry.cachedAt.toIso8601String(),
    'currentGeneration': entry.generation == httpCacheVersions.generation,
  };
}

/// Removes only the temporary entry created by the network self-test.
Future<void> removeDiagnosticCacheEntry(String key) async {
  if (!key.startsWith('network-diagnostic:')) {
    throw ArgumentError('Only diagnostic cache entries may be removed');
  }
  final file = await _cacheFile(key);
  if (await file.exists()) await file.delete();
}
