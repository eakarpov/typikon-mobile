import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:typikon/api/http_cache_version.dart';
import 'package:typikon/api/menology.dart';
import 'package:typikon/dto/menology.dart';
import 'package:typikon/pages/menology_page.dart';

final _portalDay = File('test/fixtures/release_260/menology-day.html');

class _VersionStorage implements HttpCacheVersionStorage {
  HttpCacheVersionState state = const HttpCacheVersionState();

  @override
  Future<HttpCacheVersionState> read() async => state;
  @override
  Future<void> write(HttpCacheVersionState value) async => state = value;
}

class _ScreenApi extends MenologyApi {
  _ScreenApi(HttpCacheVersions versions) : super(versions: versions);

  @override
  Future<MenologyRange> range(String ustav, MenologyMonth month) async =>
      const MenologyRange({}, true);

  @override
  Future<dom.Element> day(String ustav, String civilDate) async =>
      html.parseFragment(_dayFixture).querySelector('article')!;
}

late final String _dayFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => _dayFixture = _portalDay.readAsStringSync());

  test(
    'calendar matches web boundaries and separates display from civil date',
    () {
      final day = DateTime.utc(2026, 12, 13);
      expect(displayedMenologyDate(day, MenologyStyle.julian), (
        year: 2026,
        month: 11,
        day: 30,
      ));
      expect(displayedMenologyDate(day, MenologyStyle.revised), (
        year: 2026,
        month: 12,
        day: 13,
      ));
      expect(
        displayedMenologyDate(DateTime.utc(2100, 3, 14), MenologyStyle.julian),
        (year: 2100, month: 2, day: 29),
      );
      expect(
        displayedMenologyDate(DateTime.utc(2800, 2, 29), MenologyStyle.revised),
        (year: 2800, month: 3, day: 1),
      );
      final year = menologyYear(
        year: 2026,
        churchYear: true,
        style: MenologyStyle.gregorian,
        churchStyle: MenologyStyle.julian,
      );
      expect(year.length, 13);
      expect(year.first.days.first.civil, '2026-09-14');
      expect(year.last.days.last.civil, '2027-09-13');
      expect(year.first.leading, 0);
      expect(
        menologyYearOf(
          DateTime.utc(2026, 9, 13),
          churchYear: true,
          churchStyle: MenologyStyle.julian,
        ),
        2025,
      );
    },
  );

  test(
    'range and cards reuse the server revision and keep good offline data',
    () async {
      final dir = await Directory.systemTemp.createTemp('menology-cache-');
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await dir.delete(recursive: true);
      });
      final storage = _VersionStorage();
      String? revision = 'first';
      var partial = false;
      var requests = 0;
      final client = MockClient((req) async {
        requests++;
        expect(req.url.queryParameters['ustav'], defaultMenologyUstav);
        if (req.url.path == '/mesyatseslov') {
          return http.Response.bytes(utf8.encode(_dayFixture), 200);
        }
        expect(req.url.path, '/api/mesyatseslov/range');
        expect(req.url.queryParameters['from'], '2026-12-01');
        expect(req.url.queryParameters['to'], '2026-12-31');
        return http.Response(
          jsonEncode({
            'days': [
              for (var i = 1; i <= (partial ? 30 : 31); i++)
                {
                  'date': '2026-12-${i.toString().padLeft(2, '0')}',
                  'sign': 'polieley',
                  'fasting': revision == 'first' ? 'fast' : 'mixed',
                  'feasts': [],
                },
            ],
            'failed': [if (partial) '2026-12-31'],
          }),
          200,
        );
      });
      final initial = HttpCacheVersions(
        appBuild: 'app1',
        storage: storage,
        fetchServerVersion: () async => revision,
      );
      addTearDown(initial.dispose);
      final api = MenologyApi(client: client, versions: initial);
      final month = menologyYear(
        year: 2026,
        churchYear: false,
        style: MenologyStyle.gregorian,
        churchStyle: MenologyStyle.julian,
      ).last;
      expect(
        (await api.range(defaultMenologyUstav, month)).marks,
        hasLength(31),
      );
      final day = await api.day(defaultMenologyUstav, '2026-12-13');
      expect(day.text, contains('Рождественский пост'));
      expect(day.text, contains('Святые и памяти'));
      expect(requests, 2);
      final upgraded = HttpCacheVersions(
        appBuild: 'app2',
        storage: storage,
        fetchServerVersion: () async => revision,
      );
      addTearDown(upgraded.dispose);
      final next = MenologyApi(client: client, versions: upgraded);
      await next.range(defaultMenologyUstav, month);
      await next.day(defaultMenologyUstav, '2026-12-13');
      expect(requests, 2);

      revision = 'second';
      partial = true;
      await upgraded.check(force: true);
      final saved = await next.range(defaultMenologyUstav, month);
      expect(saved.complete, isTrue);
      expect(saved.marks.values.first.fasting, 'fast');
      expect(requests, 3);
      partial = false;
      expect(
        (await next.range(
          defaultMenologyUstav,
          month,
        )).marks.values.first.fasting,
        'mixed',
      );
      expect(requests, 4);
      await next.range(defaultMenologyUstav, month);
      expect(requests, 4);
      revision = null;
      await upgraded.check(force: true);
      expect((await next.range(defaultMenologyUstav, month)).complete, isTrue);
      expect(
        (await next.day(defaultMenologyUstav, '2026-12-13')).text,
        contains('Рождественский пост'),
      );
      expect(requests, 4);
    },
  );

  testWidgets('a date opens the portal details in a native sheet', (
    tester,
  ) async {
    final versions = HttpCacheVersions(
      storage: _VersionStorage(),
      fetchServerVersion: () async => 'test',
    );
    addTearDown(versions.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MenologyPage(
          api: _ScreenApi(versions),
          now: () => DateTime.utc(2026, 12, 13),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('13'));
    await tester.pumpAndSettle();
    expect(find.text('13.12.2026'), findsOneWidget);
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    expect(
      find.textContaining('Церковная дата', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Рождественский пост', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Основание'), findsOneWidget);
  });
}
