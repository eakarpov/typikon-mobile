import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/components/continue_reading.dart';
import 'package:typikon/dto/full_book.dart';
import 'package:typikon/pages/full_book_page.dart';
import 'package:typikon/store/full_book_position.dart';
import 'package:typikon/store/reading_progress.dart';
import 'package:typikon/utils/book_document.dart';

String fixture(String name) =>
    File('test/fixtures/release_260/$name.json').readAsStringSync();
const opening = FullBookAddress('chasoslov-grc', title: 'Греческий Часослов');
const outline = FullBookMetadata('Часослов', [
  (id: 's1', label: 'Начало книги'),
  (id: 's21', label: 'Раздел два'),
], []);

BookDocument document(String title, {String? section}) => BookDocument(
  html: '<p>$title</p>',
  title: title,
  version: 'v1',
  section: section,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('публичные ответы задают каталог, якорь, ресурсы и ссылки книги', () {
    final catalog = FullBookCatalog.fromJson(
      jsonDecode(fixture('engine-catalog')),
    );
    expect(catalog.books, hasLength(66));
    final book = prepareBookDocument((opening, fixture('horologion')));
    expect(book.section, 's1');
    expect(book.sections.any((section) => section.id == 's21'), isTrue);
    expect(
      book.editions.any((edition) => edition.address.alias == 'chasoslov-fr'),
      isTrue,
    );
    expect(
      book.html,
      contains('https://www.typikon.info/library/chasoslov-grc?asset='),
    );
    expect(book.html, contains('version=${book.version}'));
    expect(book.html, contains('OldStandard-Regular.woff2'));
    final record = prepareBookDocument((
      const FullBookAddress('chasoslov-grc', records: true),
      fixture('horologion-record'),
    ));
    expect(record.html, contains('record-text'));
    expect(record.html, contains('/library/chasoslov-grc?anchor='));
    expect(
      FullBookAddress.fromUri(
        Uri.parse('/library/chasoslov-grc?section=s21#b-fragment'),
      )?.query,
      {'section': 's21', 'anchor': 'b-fragment'},
    );
    expect(FullBookAddress.fromUri(Uri.parse('/library/catalog')), isNull);
    expect(
      FullBookAddress.fromUri(
        Uri.parse('https://other.invalid/library/chasoslov-grc'),
      ),
      isNull,
    );
  });

  test(
    'книжный HTML сохраняет рубрики, таблицы и фуригану без активного содержимого',
    () {
      final result = prepareBookDocument((
        opening,
        jsonEncode({
          'alias': opening.alias,
          'title': 'Книга',
          'version': 'v1',
          'css': '.red {color:red}',
          'main':
              '<article lang="ja"><table><tr><td class="red">Рубрика</td></tr></table>'
              '<ruby>漢<rt>かん</rt></ruby><script>alert(1)</script><iframe src="https://escape.invalid/"></iframe>'
              '<img src="https://escape.invalid/a.png" onerror="alert(1)"><a href="javascript:alert(1)">Ссылка</a></article>',
        }),
      ));
      expect(result.html, contains('<ruby>漢<rt>かん</rt></ruby>'));
      expect(result.html, contains('<table>'));
      expect(result.html, contains('.red {color:red}'));
      expect(result.html, isNot(contains('alert(1)')));
      expect(result.html, isNot(contains('escape.invalid')));
    },
  );

  test('читалка передаёт тему приложения, сохраняя переменную киновари', () {
    final book = prepareBookDocument((opening, fixture('horologion')));
    final dark = book.htmlForTheme(dark: true);
    final light = book.htmlForTheme(dark: false);
    expect(dark, contains('<html data-book-theme="dark">'));
    expect(light, contains('<html data-book-theme="light">'));
    expect(dark, contains('--ink: #f5f2ea; --red: #f18b7c'));
    expect(
      dark,
      contains('.full-book .color-red,.full-book .h6cc{color:var(--red)}'),
    );
    expect(dark, contains('html[data-book-theme] .full-book .ja-page'));
  });

  test(
    'цвет строк из PDF подстраивается под тему, остальные стили сохраняются',
    () {
      const address = FullBookAddress('octoechos-et');
      final book = prepareBookDocument((
        address,
        jsonEncode({
          'alias': address.alias,
          'title': 'Октоих',
          'version': 'v1',
          'css': '',
          'main':
              '<article lang="et"><p class="estonian-line">'
              '<span style="color:#000000;font-size:18px;">Текст</span>'
              '<span style="color:#ff0000;font-size:18px;">Рубрика</span>'
              '<span style="background-color:black; color: rgb(0, 0, 0) !important">Ещё текст</span>'
              '<span style="color:#246">Другой цвет</span>'
              '</p></article>',
        }),
      ));
      expect(
        book.html,
        contains('color:var(--mobile-inline-ink, #000000);font-size:18px'),
      );
      expect(
        book.html,
        contains('color:var(--mobile-inline-red, #ff0000);font-size:18px'),
      );
      expect(
        book.html,
        contains(
          'background-color:black; color: var(--mobile-inline-ink, rgb(0, 0, 0)) !important',
        ),
      );
      expect(book.html, contains('style="color:#246"'));
    },
  );

  testWidgets('видно оглавление, пока старый запрос раздела ожидает ответа', (
    tester,
  ) async {
    final metadata = Completer<FullBookMetadata>();
    final first = Completer<BookDocument>();
    final second = Completer<BookDocument>();
    final requests = <FullBookAddress>[];
    await tester.pumpWidget(
      MaterialApp(
        home: FullBookPage(
          address: opening,
          loadMetadata: (_) => metadata.future,
          loadDocument: (address) {
            requests.add(address);
            return requests.length == 1 ? first.future : second.future;
          },
          viewport: (_, document, _, _, _, _) =>
              Text('Текст: ${document.title}'),
        ),
      ),
    );
    expect(find.text('Греческий Часослов'), findsOneWidget);
    await tester.tap(find.byTooltip('Оглавление'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    metadata.complete(outline);
    await tester.pump();
    await tester.tap(find.text('Раздел два'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(requests.last.query['section'], 's21');
    second.complete(document('Новый раздел', section: 's21'));
    await tester.pumpAndSettle();
    expect(find.text('Текст: Новый раздел'), findsOneWidget);
    first.complete(document('Прежний текст', section: 's1'));
    await tester.pumpAndSettle();
    expect(find.text('Текст: Прежний текст'), findsNothing);
  });

  testWidgets(
    'текст открывается при медленном оглавлении, повторяет только свой запрос',
    (tester) async {
      final metadata = Completer<FullBookMetadata>();
      final first = Completer<BookDocument>();
      var documents = 0;
      var outlines = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: FullBookPage(
            address: opening,
            loadMetadata: (_) {
              outlines++;
              return metadata.future;
            },
            loadDocument: (_) {
              documents++;
              return documents == 1
                  ? first.future
                  : Future.value(document('Готово'));
            },
            viewport: (_, document, _, _, _, _) =>
                Text('Текст: ${document.title}'),
          ),
        ),
      );
      first.completeError(StateError('network'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(find.text('Текст: Готово'), findsOneWidget);
      expect(documents, 2);
      expect(outlines, 1);
      expect(metadata.isCompleted, isFalse);
      metadata.complete(outline);
      await tester.pumpAndSettle();
    },
  );

  test('продолжение открывает сохранённый раздел и точную позицию', () async {
    final address = opening.withQuery({
      'section': 's21',
      'version': 'v1',
      'script': 'Geor',
    });
    await saveFullBookPosition(
      FullBookPosition(address, 'Греческий Часослов', 415, 10000000, 0.3),
    );
    final saved = (await getAllReadingProgress()).single;
    final route = continueReadingTarget(saved.id);
    expect(route.name, '/library');
    final target = route.arguments as FullBookOpen;
    expect(target.address.query, address.query);
    expect(target.offset, 415);
  });
}
