import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/api/offline_day.dart';
import 'package:typikon/dto/calendar.dart';
import 'package:typikon/dto/full_book.dart';
import 'package:typikon/dto/ordo_selection.dart';
import 'package:typikon/store/full_book_downloads.dart';
import 'package:typikon/store/offline_downloads.dart';
import 'package:typikon/utils/book_document.dart';
import 'package:typikon/utils/offline_book_server.dart';

String fixture(String name) =>
    File('test/fixtures/release_260/$name.json').readAsStringSync();

http.Response jsonResponse(Map<String, dynamic> data) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), 200);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'литургическая дата и гражданская дата вечернего стояния различаются',
    () {
      const date = '2026-12-10';
      final schedule = OrdoSchedule.fromJson(
        jsonDecode(fixture('service-day')),
        date,
      );
      final variant = schedule.variants.firstWhere(
        (v) => v.key == 'znamenie-james',
      );
      final evening = variant.standings.first;
      final morning = variant.standings.last;
      expect(evening.civil, '2026-12-09');
      expect(morning.civil, date);
      expect(
        OrdoSelection(
          date,
          variant.key,
          evening.key,
          evening.services.first.key,
        ).query,
        {
          'date': date,
          'variant': 'znamenie-james',
          'part': '2026-12-09:vecher',
          'service': 'vespers',
        },
      );
      expect(
        () => OrdoSchedule.fromJson(
          jsonDecode(fixture('service-day')),
          evening.civil,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'день сохраняет тексты между запусками и повторяет только пропуски',
    () async {
      const date = '2026-12-10';
      final directory = await Directory.systemTemp.createTemp(
        'typikon-offline-day-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final requests = <String>[];
      Future<http.Response> initialDay(String date) async => jsonResponse({
        'date': date,
        'day': {
          'readings': [
            {
              'slot': 'h1',
              'title': 'На первом часе',
              'items': [
                for (final id in ['one', 'two'])
                  {
                    'text': {'id': id, 'name': 'Чтение $id'},
                  },
              ],
            },
          ],
        },
      });
      Future<http.Response> text(String id) async {
        requests.add(id);
        if (id == 'two' && requests.where((x) => x == id).length == 1) {
          return http.Response('', 503);
        }
        return jsonResponse({'id': id, 'content': 'Сохранённый текст $id'});
      }

      final initial = await downloadDayReadings(
        date,
        storage: OfflineStore(directory),
        loadDay: initialDay,
        loadText: text,
      );
      expect(initial.saved, 2);
      expect(initial.missing, ['Чтение two']);

      final reopened = OfflineStore(directory);
      final partial = CalendarDay.fromJson(
        (await reopened.readJson(offlineCalendarBucket, date))!,
      );
      expect(
        partial.readings.single.items.first.content,
        'Сохранённый текст one',
      );
      expect(partial.readings.single.items.last.content, isEmpty);

      final retried = await downloadDayReadings(
        date,
        storage: reopened,
        loadDay: (_) async => throw StateError('Календарь уже был сохранён'),
        loadText: text,
      );
      expect(retried.complete, isTrue);
      expect(requests, ['one', 'two', 'two']);
      final day = CalendarDay.fromJson(
        (await reopened.readJson(offlineCalendarBucket, date))!,
      );
      expect(day.readings.single.items.last.content, 'Сохранённый текст two');
    },
  );

  test('читалка отдаёт сохранённый раздел и его ресурсы с loopback', () async {
    const address = FullBookAddress('chasoslov-grc', query: {'section': 's21'});
    final online = prepareBookDocument((
      address,
      fixture('horologion-section'),
    ));
    final source = online.resources.firstWhere((url) => url.endsWith('.woff2'));
    final index = {
      'sections': [
        {
          'section': 's21',
          'version': online.version,
          'script': '',
          'anchors': online.anchors.toList(),
        },
      ],
    };
    expect(findSavedBookSection(address, index)?['section'], 's21');
    expect(
      findSavedBookSection(address.withQuery({'version': 'other'}), index),
      isNull,
    );
    expect(
      findSavedBookSection(
        address.withQuery({'section': null, 'anchor': online.anchors.first}),
        index,
      ),
      isNotNull,
    );
    final document = prepareOfflineBookDocument((
      address,
      fixture('horologion-section'),
      {source: 'assets/font'},
    ));
    final directory = await Directory.systemTemp.createTemp(
      'typikon-offline-book-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final storage = OfflineStore(directory);
    await storage.writeJson(offlineBookAssets, source, {
      'data': 'data:font/woff2;base64,AQID',
    });
    final server = await OfflineBookServer.open(
      document,
      store: storage,
      dark: true,
    );
    addTearDown(server.close);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    Future<HttpClientResponse> get(Uri uri) async =>
        (await client.getUrl(uri)).close();
    final page = await get(server.url);
    expect(page.statusCode, HttpStatus.ok);
    final body = await utf8.decoder.bind(page).join();
    expect(body, contains('url("assets/font")'));
    expect(body, contains('<html data-book-theme="dark">'));
    final local = await get(server.url.resolve('assets/font'));
    expect(local.headers.contentType?.mimeType, 'font/woff2');
    expect(await local.expand((chunk) => chunk).toList(), [1, 2, 3]);
    final outside = await get(server.url.resolve('/assets/font'));
    expect(outside.statusCode, HttpStatus.notFound);
    await outside.drain<void>();
  });
}
