import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../dto/menology.dart';
import 'cached_fetch.dart';
import 'client.dart';
import 'constants.dart';
import 'http_cache_version.dart';

class MenologyApi {
  MenologyApi({http.Client? client, HttpCacheVersions? versions})
    : _client = client ?? apiClient,
      versions = versions ?? httpCacheVersions;

  final http.Client _client;
  final HttpCacheVersions versions;
  final _pending = <(Uri, String), Future<http.Response>>{};

  Future<List<MenologyUstav>> ustavy() async {
    final body = await _request(
      '/api/ordo/web/reference',
      {},
      (body) => _ustavy(jsonDecode(body) as List).isNotEmpty,
      extract: (body) => compute(_extractUstavy, body),
    );
    return _ustavy(jsonDecode(body) as List);
  }

  List<MenologyUstav> _ustavy(List json) => [
    for (final item in json)
      MenologyUstav(
        item['ustav'] as String,
        item['label'] as String,
        item['style'] == 'new-julian'
            ? MenologyStyle.revised
            : MenologyStyle.julian,
      ),
  ];

  Future<MenologyRange> range(String ustav, MenologyMonth month) async {
    MenologyRange parse(String body) =>
        MenologyRange.fromJson(jsonDecode(body) as Map<String, dynamic>, month);
    final body = await _request('/api/mesyatseslov/range', {
      'ustav': ustav,
      'from': month.days.first.civil,
      'to': month.days.last.civil,
    }, (body) => parse(body).complete);
    return parse(body);
  }

  Future<Element> day(String ustav, String civilDate) async {
    final body = await _request(
      '/mesyatseslov',
      {'ustav': ustav, 'date': civilDate},
      (body) =>
          _card(
            html.parseFragment(body).querySelectorAll(_cardSelector),
            civilDate,
          ) !=
          null,
      extract: (body) => compute(_extractDay, (body, ustav, civilDate)),
    );
    final card = _card(
      html.parseFragment(body).querySelectorAll(_cardSelector),
      civilDate,
    );
    if (card == null) throw const FormatException('Menology card unavailable');
    return card;
  }

  Future<String> _request(
    String path,
    Map<String, String> query,
    bool Function(String) valid, {
    FutureOr<String> Function(String)? extract,
  }) async {
    final uri = Uri.parse('$apiBaseUrl$path').replace(queryParameters: query);
    await versions.check();
    final request = (uri, versions.serverGeneration);
    final response = await _pending.putIfAbsent(
      request,
      () =>
          cachedFetch(
            'menology-v1:$uri',
            () async {
              final response = await _client
                  .get(uri)
                  .timeout(const Duration(seconds: 55));
              if (response.statusCode != 200) return response;
              final body = utf8.decode(response.bodyBytes);
              return http.Response(
                extract == null ? body : await extract(body),
                200,
                headers: {'content-type': 'text/plain; charset=utf-8'},
              );
            },
            ttl: null,
            versions: versions,
            isCacheable: valid,
            keepSavedOnInvalidResponse: true,
            serverVersionOnly: true,
          ).whenComplete(() {
            _pending.remove(request);
          }),
    );
    if (response.statusCode != 200) {
      throw StateError('Menology request failed: ${response.statusCode}');
    }
    return response.body;
  }
}

const _cardSelector = 'article[aria-label="Карточка дня"]';

Element? _card(Iterable<Element> cards, String date) {
  for (final card in cards) {
    if (card.querySelector('time')?.attributes['datetime'] == date &&
        card.children.where((element) => element.localName == 'dl').length >=
            2) {
      return card;
    }
  }
  return null;
}

String _extractUstavy(String body) {
  final raw = jsonDecode(body) as Map<String, dynamic>;
  return jsonEncode(raw['options']['ustavy'] as List);
}

// The portal exposes the full card in the server-rendered page. Cache only
// the card fragment and render its text and links without executing HTML.
String _extractDay((String, String, String) input) {
  final (body, ustav, civilDate) = input;
  final document = html.parse(body);
  final applied = document.querySelector(
    'select[name="ustav"] option[selected]',
  );
  if (applied?.attributes['value'] != ustav) {
    throw const FormatException('Different menology profile');
  }
  final card = _card(document.querySelectorAll(_cardSelector), civilDate);
  if (card == null) throw const FormatException('Menology card unavailable');
  return card.outerHtml;
}
