import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/fonts/reading_fonts.dart';
import 'package:typikon/pages/reading_fonts_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Uint8List bytes;
  late Map<String, dynamic> manifest;
  late int downloads, registrations;
  late bool offline, corrupt;
  final managers = <ReadingFonts>[];

  Map<String, dynamic> makeFont(Uint8List data) => {
    'id': 'sample',
    'label': 'Дополнительный',
    'path': 'sample.otf',
    'sha256': sha256.convert(data).toString(),
    'size': data.length,
    'license': 'SIL OFL 1.1',
    'licenseText': 'License fixture',
  };

  ReadingFonts manager() {
    final fonts = ReadingFonts(
      directory: () async => dir,
      register: (family, data) async {
        registrations++;
        expect(data.sublist(0, 4), [79, 84, 84, 79]);
      },
      client: MockClient((request) async {
        if (offline) throw const SocketException('offline');
        if (request.url.path.endsWith('catalog.json'))
          return http.Response(
            jsonEncode(manifest),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        downloads++;
        return http.Response.bytes(
          corrupt ? List.filled(bytes.length, 0) : bytes,
          200,
        );
      }),
    );
    managers.add(fonts);
    return fonts;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('typikon-fonts-');
    bytes = Uint8List.fromList([79, 84, 84, 79, 1, 2, 3, 4, 5, 6, 7, 8]);
    downloads = registrations = 0;
    offline = corrupt = false;
    manifest = {
      'version': 1,
      'fonts': [
        {'id': 'monomakh'},
        {'id': 'old-standard'},
        makeFont(bytes),
      ],
      'groups': [
        {
          'id': 'church',
          'label': 'Церковнославянский',
          'defaultFont': 'monomakh',
          'baseFamily': 'Monomakh',
          'fonts': ['monomakh', 'sample'],
          'languages': ['cu'],
        },
        {
          'id': 'civil',
          'label': 'Гражданский',
          'defaultFont': 'old-standard',
          'baseFamily': 'OldStandard',
          'fonts': ['old-standard'],
          'languages': [],
        },
      ],
    };
  });
  tearDown(() async {
    for (final m in managers) {
      m.dispose();
    }
    managers.clear();
    await dir.delete(recursive: true);
  });

  test(
    'defaults are bundled, catalog refresh does not download fonts',
    () async {
      expect(ReaderFontCatalog.fromJson(manifest).fonts.length, 3);
      final fonts = manager();
      await fonts.restoreLocal();
      expect(fonts.resolve('Monomakh'), 'Monomakh');
      await fonts.refreshCatalog();
      expect(downloads, 0);
      expect(fonts.catalog.fonts.length, 3);
    },
  );
  test('downloads once and restores the verified font offline', () async {
    final fonts = manager();
    await fonts.restoreLocal();
    await fonts.refreshCatalog();
    await Future.wait([
      fonts.select('church', 'sample'),
      fonts.select('church', 'sample'),
    ]);
    expect(downloads, 1);
    expect(registrations, 1);
    final family = fonts.resolve('Monomakh');
    expect(family, startsWith('Typikon_sample_'));
    offline = true;
    final restored = manager();
    await restored.restoreLocal();
    expect(restored.resolve('Monomakh'), family);
    expect(downloads, 1);
    expect(registrations, 2);
    await restored.refreshCatalog();
    expect(restored.catalogError, isNotNull);
    expect(restored.resolve('Monomakh'), family);
    await restored.select('church', 'monomakh');
    expect(restored.resolve('Monomakh'), 'Monomakh');
    expect(restored.resolve(family), 'Monomakh');
  });
  test(
    'a previously downloaded font can be selected offline after restart',
    () async {
      final fonts = manager();
      await fonts.restoreLocal();
      await fonts.refreshCatalog();
      await fonts.select('church', 'sample');
      await fonts.select('church', 'monomakh');
      offline = true;
      final restored = manager();
      await restored.restoreLocal();
      expect(restored.isDownloaded(restored.catalog.font('sample')), isTrue);
      await restored.select('church', 'sample');
      expect(downloads, 1);
      expect(restored.resolve('Monomakh'), startsWith('Typikon_sample_'));
    },
  );
  test('failed integrity check keeps previous selection', () async {
    final fonts = manager();
    await fonts.restoreLocal();
    await fonts.refreshCatalog();
    corrupt = true;
    await expectLater(fonts.select('church', 'sample'), throwsFormatException);
    expect(fonts.resolve('Monomakh'), 'Monomakh');
    expect(registrations, 0);
    expect(
      (await Directory('${dir.path}/reading_fonts').list().toList())
          .whereType<File>()
          .where((f) => f.path.endsWith('.font')),
      isEmpty,
    );
  });
  test(
    'corrupted disk cache falls back without network, explicit retry repairs it',
    () async {
      final fonts = manager();
      await fonts.restoreLocal();
      await fonts.refreshCatalog();
      await fonts.select('church', 'sample');
      final file =
          (await Directory('${dir.path}/reading_fonts').list().toList())
              .whereType<File>()
              .firstWhere((f) => f.path.endsWith('.font'));
      await file.writeAsBytes([0]);
      offline = true;
      final restored = manager();
      await restored.restoreLocal();
      expect(restored.resolve('Monomakh'), 'Monomakh');
      expect(downloads, 1);
      offline = false;
      await restored.select('church', 'sample');
      expect(downloads, 2);
      expect(restored.resolve('Monomakh'), startsWith('Typikon_sample_'));
    },
  );
  test(
    'catalog updates do not silently replace the selected version',
    () async {
      final fonts = manager();
      await fonts.restoreLocal();
      await fonts.refreshCatalog();
      await fonts.select('church', 'sample');
      final before = fonts.resolve('Monomakh');
      bytes = Uint8List.fromList([...bytes, 9]);
      (manifest['fonts'] as List)[2] = makeFont(bytes);
      await fonts.refreshCatalog();
      expect(fonts.resolve('Monomakh'), before);
      expect(downloads, 1);
      await fonts.select('church', 'sample');
      expect(fonts.resolve('Monomakh'), isNot(before));
      expect(downloads, 2);
    },
  );
  test(
    'catalog supports additional language groups and rejects unsafe file paths',
    () async {
      (manifest['groups'] as List).add({
        'id': 'greek',
        'label': 'Греческий',
        'defaultFont': 'old-standard',
        'baseFamily': 'Greek',
        'fonts': ['old-standard', 'sample'],
        'languages': ['grc'],
      });
      final fonts = manager();
      await fonts.restoreLocal();
      await fonts.refreshCatalog();
      await fonts.select('greek', 'sample');
      expect(
        fonts.resolve('OldStandard', language: 'grc'),
        startsWith('Typikon_sample_'),
      );
      expect(fonts.resolve('Monomakh', language: 'cu'), 'Monomakh');
      final bad = makeFont(bytes)..['path'] = '../../sample.otf';
      expect(() => ReaderFont.fromJson(bad), throwsFormatException);
    },
  );
  testWidgets('selection applies after loading and provides a preview', (
    tester,
  ) async {
    final fonts = manager();
    await tester.runAsync(() async {
      await fonts.restoreLocal();
      await fonts.refreshCatalog();
    });
    await tester.pumpWidget(MaterialApp(home: ReadingFontsPage(fonts: fonts)));
    await tester.pumpAndSettle();
    expect(downloads, 0);
    await tester.tap(find.text('Дополнительный'));
    // File I/O uses real event-loop turns while Flutter frames use a fake clock.
    for (var attempt = 0; attempt < 200; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (fonts.resolve('Monomakh').startsWith('Typikon_sample_') &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty)
        break;
    }
    await tester.pumpAndSettle();
    expect(downloads, 1);
    final preview = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('Помѧнѝ'),
    );
    expect(
      tester.widget<Text>(preview).style!.fontFamily,
      startsWith('Typikon_sample_'),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
