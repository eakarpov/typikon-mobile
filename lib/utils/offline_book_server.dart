import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../store/full_book_downloads.dart';
import '../store/offline_downloads.dart';
import 'book_document.dart';

/// The WebView reads locally downloaded fonts and images one at a time.
/// The loopback server lives only while the saved document is displayed.
class OfflineBookServer {
  static const _headers = {
    'X-Content-Type-Options': 'nosniff',
    'Cache-Control': 'no-store',
  };
  final HttpServer _server;
  final Uri url;

  const OfflineBookServer._(this._server, this.url);

  static Future<OfflineBookServer> open(
    BookDocument document, {
    OfflineStore store = offlineStore,
    bool dark = false,
  }) async {
    final page = document.htmlForTheme(dark: dark);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final random = Random.secure();
    final token = base64UrlEncode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    final path = '/$token/';
    final url = Uri.parse('http://127.0.0.1:${server.port}$path');
    server.listen((request) async {
      final response = request.response;
      try {
        _headers.forEach(response.headers.set);
        final target = request.uri.path;
        if (request.method == 'GET' &&
            request.uri.query.isEmpty &&
            target == path) {
          response.headers.contentType = ContentType.html;
          response.write(page);
        } else if (request.method == 'GET' &&
            request.uri.query.isEmpty &&
            target.startsWith(path)) {
          final source = document.localAssets[target.substring(path.length)];
          final item = source == null
              ? null
              : await store.readJson(offlineBookAssets, source);
          final data = item?['data'];
          if (data is String) {
            final uri = UriData.parse(data);
            response.headers.contentType = ContentType.parse(uri.mimeType);
            response.add(uri.contentAsBytes());
          } else {
            response.statusCode = HttpStatus.notFound;
          }
        } else {
          response.statusCode = HttpStatus.notFound;
        }
        await response.close();
      } catch (_) {
        try {
          await response.close();
        } catch (_) {
          /* Browser navigated away. */
        }
      }
    });
    return OfflineBookServer._(server, url);
  }

  Future<void> close() async {
    await _server.close(force: true);
  }
}
