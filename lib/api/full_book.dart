import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../store/offline_downloads.dart';
import '../store/full_book_downloads.dart';

import '../dto/full_book.dart';
import '../utils/book_document.dart';
import 'cached_fetch.dart';
import 'client.dart';
import 'constants.dart';

class FullBookUnavailable implements Exception {
  const FullBookUnavailable();
}

Map<String, dynamic> _decode(String body) =>
    jsonDecode(body) as Map<String, dynamic>;

typedef _BookPayload = (String, String?);

Future<String> _get(
  Uri uri, {
  required void Function(_BookPayload) validate,
  String? alias,
}) async {
  final key = sha256.convert(utf8.encode(uri.toString()));
  final response = await cachedFetch('full-book:$key', () async {
    final response = await apiClient
        .get(uri)
        .timeout(const Duration(seconds: 35));
    if (response.statusCode == 200) {
      await compute(validate, (response.body, alias));
    }
    return response;
  }, ttl: const Duration(hours: 2));
  if (response.statusCode == 404) throw const FullBookUnavailable();
  if (response.statusCode != 200) {
    throw StateError('Book HTTP ${response.statusCode}');
  }
  return response.body;
}

void _validateCatalog(_BookPayload payload) {
  final (body, _) = payload;
  FullBookCatalog.fromJson(_decode(body));
}

void _validateMetadata(_BookPayload payload) {
  final (body, alias) = payload;
  FullBookMetadata.fromJson(_decode(body), alias!);
}

void _validateDocument(_BookPayload payload) {
  final (body, alias) = payload;
  final data = _decode(body);
  validateBookFragment(data);
  if (data['alias'] != alias) {
    throw const FormatException('Unexpected book alias');
  }
}

Future<FullBookCatalog>? _activeCatalog;

Future<FullBookCatalog> getFullBookCatalog() => _activeCatalog ??=
    _get(
          Uri.parse('$apiBaseUrl/library/catalog.json'),
          validate: _validateCatalog,
        )
        .then((body) => FullBookCatalog.fromJson(_decode(body)))
        .catchError((Object error) async {
          final saved = await offlineStore.listJson(offlineBookIndexes);
          if (saved.isEmpty) throw error;
          return FullBookCatalog([
            for (final book in saved)
              if (book['alias'] is String && book['title'] is String)
                FullBookEdition(
                  book['alias'],
                  book['title'],
                  'Сохранённые разделы',
                ),
          ]);
        })
        .whenComplete(() => _activeCatalog = null);

Future<FullBookMetadata> getFullBookMetadata(FullBookAddress address) async {
  final saved = await offlineStore.readJson(offlineBookIndexes, address.alias);
  final metadata = saved?['metadata'];
  if (metadata is Map<String, dynamic> &&
      (address.query['version'] == null ||
          metadata['version'] == address.query['version'])) {
    return FullBookMetadata.fromJson(metadata, address.alias);
  }
  return FullBookMetadata.fromJson(await _loadMetadata(address), address.alias);
}

Future<Map<String, dynamic>> _loadMetadata(FullBookAddress address) async {
  final query = {
    for (final field in ['version', 'script']) field: ?address.query[field],
  };
  final uri = Uri.parse(apiBaseUrl).replace(
    pathSegments: ['library', address.alias, 'reader-meta.json'],
    queryParameters: query.isEmpty ? null : query,
  );
  return _decode(
    await _get(uri, validate: _validateMetadata, alias: address.alias),
  );
}

Future<String> _loadFragment(FullBookAddress address) {
  final uri = Uri.parse(apiBaseUrl).replace(
    pathSegments: ['api', 'library', 'reader', address.alias],
    queryParameters: {...address.query, if (address.records) 'view': 'records'},
  );
  return _get(uri, validate: _validateDocument, alias: address.alias);
}

Future<BookDocument> getFullBookDocument(FullBookAddress address) async {
  final index = await offlineStore.readJson(offlineBookIndexes, address.alias);
  final saved = findSavedBookSection(address, index);
  if (saved != null) {
    final entry = await offlineStore.readJson(
      offlineBookFragments,
      saved['key'] as String,
    );
    if (entry?['body'] case final String body) {
      final resources = <String, String>{};
      await Future.wait(
        (saved['resources'] as List? ?? const []).whereType<String>().map((
          uri,
        ) async {
          if (await offlineStore.contains(offlineBookAssets, uri)) {
            resources[uri] = 'assets/${sha256.convert(utf8.encode(uri))}';
          }
        }),
      );
      final target = address.withQuery({'section': saved['section'] as String});
      return compute(prepareOfflineBookDocument, (target, body, resources));
    }
  }
  final body = await _loadFragment(address);
  return compute(prepareBookDocument, (address, body));
}

Future<Map<String, bool>> savedFullBookSections(FullBookAddress address) async {
  final index = await offlineStore.readJson(offlineBookIndexes, address.alias);
  return {
    for (final item in savedBookSections(index))
      if ((address.query['version'] == null ||
              item['version'] == address.query['version']) &&
          (address.query['script'] == null ||
              item['script'] == address.query['script']))
        item['section'] as String:
            (item['missing'] as List? ?? const []).isEmpty,
  };
}

final _bookJobs = <String, Future<void>>{};

Future<OfflineReport> downloadFullBookSections(
  FullBookAddress address,
  Map<String, String> sections,
) {
  final alias = address.alias;
  final job = (_bookJobs[alias] ?? Future<void>.value()).then(
    (_) => _downloadSections(address, sections),
  );
  final fence = job.then<void>((_) {}, onError: (Object _) {});
  _bookJobs[alias] = fence;
  unawaited(
    fence.whenComplete(() {
      if (identical(_bookJobs[alias], fence)) _bookJobs.remove(alias);
    }),
  );
  return job;
}

Future<OfflineReport> _downloadSections(
  FullBookAddress address,
  Map<String, String> sections,
) async {
  final index =
      await offlineStore.readJson(offlineBookIndexes, address.alias) ??
      {'alias': address.alias};
  final entries = savedBookSections(index);
  final missing = <String>[];
  var saved = 0;
  // Metadata is useful offline, but its failure does not stop opening sections.
  final metadata = _loadMetadata(
    address,
  ).then<Map<String, dynamic>?>((value) => value, onError: (Object _) => null);
  for (final section in sections.entries) {
    try {
      final target = FullBookAddress(
        address.alias,
        query: address.withQuery({
          'section': section.key,
          'anchor': null,
          'q': null,
          'key': null,
          'block': null,
        }).query,
      );
      final previous = findSavedBookSection(target, {'sections': entries});
      final previousBody = previous == null
          ? null
          : (await offlineStore.readJson(
                  offlineBookFragments,
                  previous['key'] as String,
                ))?['body']
                as String?;
      final body = previousBody ?? await _loadFragment(target);
      final document = await compute(prepareBookDocument, (target, body));
      final key = bookFragmentKey(
        address.alias,
        document.version,
        document.script ?? '',
        section.key,
      );
      await offlineStore.writeJson(offlineBookFragments, key, {'body': body});
      final assetsMissing = <String>[];
      final pending = document.resources.toList();
      for (var index = 0; index < pending.length; index += 3) {
        await Future.wait(
          pending.skip(index).take(3).map((url) async {
            try {
              await _downloadBookAsset(url);
            } catch (_) {
              assetsMissing.add(url);
            }
          }),
        );
      }
      if (assetsMissing.isNotEmpty)
        missing.add('${section.value}: ресурсов ${assetsMissing.length}');
      entries.removeWhere((value) => value['key'] == key);
      entries.add({
        'key': key,
        'section': section.key,
        'label': section.value,
        'version': document.version,
        'script': document.script ?? '',
        'anchors': document.anchors.toList(),
        'resources': pending,
        'missing': assetsMissing,
      });
      index['title'] = document.title;
      index['sections'] = entries;
      await offlineStore.writeJson(offlineBookIndexes, address.alias, index);
      saved++;
    } catch (_) {
      missing.add(section.value);
    }
  }
  final received = await metadata;
  if (saved > 0) {
    index['metadata'] =
        received ??
        index['metadata'] ??
        {
          'alias': address.alias,
          'title': index['title'],
          'sections': [
            for (final entry in entries)
              {'id': entry['section'], 'label': entry['label']},
          ],
        };
    await offlineStore.writeJson(offlineBookIndexes, address.alias, index);
  }
  return OfflineReport(saved, missing);
}

Future<void> _downloadBookAsset(String url) async {
  if ((await offlineStore.readJson(offlineBookAssets, url))?['data'] is String)
    return;
  final uri = Uri.parse(url);
  if (uri.scheme != 'https' ||
      uri.host != Uri.parse(apiBaseUrl).host ||
      uri.hasPort ||
      uri.userInfo.isNotEmpty) {
    throw const FormatException('Неизвестный источник книжного ресурса');
  }
  final mime = _assetMime(uri.queryParameters['asset'] ?? uri.path);
  final request = http.Request('GET', uri)..followRedirects = false;
  final response = await apiClient
      .send(request)
      .timeout(const Duration(seconds: 35));
  const maximum = 24 * 1024 * 1024;
  if (response.statusCode != 200 ||
      (response.contentLength ?? 0) > maximum ||
      response.headers['content-type']?.startsWith('text/html') == true) {
    await response.stream.listen(null).cancel();
    throw StateError('Книжный ресурс недоступен');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream.timeout(
    const Duration(seconds: 35),
  )) {
    if (bytes.length + chunk.length > maximum)
      throw const FormatException('Книжный ресурс слишком большой');
    bytes.add(chunk);
  }
  if (bytes.isEmpty) throw const FormatException('Пустой книжный ресурс');
  await offlineStore.writeJson(offlineBookAssets, url, {
    'data': 'data:$mime;base64,${base64Encode(bytes.takeBytes())}',
  });
}

String _assetMime(String name) => switch (name.split('.').last.toLowerCase()) {
  'png' => 'image/png',
  'jpg' || 'jpeg' => 'image/jpeg',
  'gif' => 'image/gif',
  'webp' => 'image/webp',
  'svg' => 'image/svg+xml',
  'avif' => 'image/avif',
  'woff2' => 'font/woff2',
  'woff' => 'font/woff',
  'ttf' => 'font/ttf',
  'otf' => 'font/otf',
  _ => throw const FormatException('Неизвестный формат книжного ресурса'),
};
