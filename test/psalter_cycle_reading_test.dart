import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/components/named_prayer_block.dart';
import 'package:typikon/domain/psalter.dart';
import 'package:typikon/dto/bible.dart';
import 'package:typikon/dto/posledovanie.dart';
import 'package:typikon/dto/prayer_text.dart';
import 'package:typikon/pages/kathisma_page.dart';
import 'package:typikon/store/models/models.dart';
import 'package:typikon/store/rootReducer.dart';
import 'package:typikon/store/psalter_prayers.dart';
import 'package:typikon/utils/reading_style.dart';

Widget host(Widget child) => StoreProvider<AppState>(
  store: Store<AppState>(appReducer, initialState: AppState.init()),
  child: MaterialApp(home: Scaffold(body: child)),
);
List<String> texts(WidgetTester t) => t
    .widgetList<Text>(find.byType(Text))
    .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
    .toList();
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'слава: доксология, аллилуия и Господи помилуй, Слава, имена, И ныне',
    (t) async {
      const prayer = NamedPrayer(
        forKind: 'living',
        text: 'Спаси́, Го́споди, роди́телей мои́х, и рабо́в Твои́х Николая.',
        italic: ['роди́телей мои́х'],
      );
      await t.pumpWidget(
        host(const NamedPrayerBlock(PsalterNamedPrayers(living: [prayer]))),
      );
      await t.pumpAndSettle();
      final rows = texts(t);
      final p = rows.indexOf(prayer.text);
      expect(
        rows.indexOf(psalterDoxology),
        lessThan(rows.indexOf(kathismaEnd)),
      );
      expect(
        rows.indexOf(kathismaEnd),
        lessThan(rows.indexOf('Слава Отцу и Сыну и Святому Духу.')),
      );
      expect(rows.indexOf('Слава Отцу и Сыну и Святому Духу.'), lessThan(p));
      expect(
        p,
        lessThan(rows.indexOf('И ныне и присно и во веки веков. Аминь.')),
      );
      final rich = t
          .widgetList<Text>(find.byType(Text))
          .firstWhere((w) => w.textSpan != null);
      final span = rich.textSpan! as TextSpan;
      expect(
        span.children!
            .whereType<TextSpan>()
            .singleWhere((s) => s.text == 'роди́телей мои́х')
            .style!
            .fontStyle,
        FontStyle.italic,
      );
    },
  );
  testWidgets('третья слава без имён сразу заканчивается перед Трисвятым', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        const Column(
          children: [
            NamedPrayerBlock(PsalterNamedPrayers(), lastSlava: true),
            ReadingText('Трисвятое'),
          ],
        ),
      ),
    );
    final rows = texts(t);
    expect(rows.indexOf(kathismaEnd), lessThan(rows.indexOf('Трисвятое')));
    expect(find.text('Слава Отцу и Сыну и Святому Духу.'), findsNothing);
  });
  testWidgets('конец круга: кафизма, её тропари, псалом 151, конечный чин', (
    t,
  ) async {
    final calls = <int>[];
    await t.pumpWidget(
      host(
        KathismaPage(
          number: 12,
          departed: true,
          openingPrayer: true,
          closingPrayer: true,
          loadChapter: (n) async {
            calls.add(n);
            return BibleChapter.fromJson({
              'book': {'id': 'psaltir'},
              'chapter': n,
              'verses': [
                {
                  'verse': 1,
                  'editions': [
                    {'chapter': n, 'verse': 1, 'content': 'Стих $n'},
                  ],
                },
              ],
            });
          },
          prayersLoader: (_) async => const PsalterNamedPrayers(),
          endingLoader: (_) async =>
              const Posledovanie(rows: [PosledovanieRow(text: 'Тропари')]),
          bookPrayersLoader: (key) async =>
              Posledovanie(rows: [PosledovanieRow(text: key)]),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(calls.where((n) => n == 151).length, 1);
    final rows = texts(t);
    expect(rows.indexOf('psaltir-before'), lessThan(rows.indexOf('Псалом 85')));
    expect(
      rows.indexOf('Тропари'),
      lessThan(rows.indexOf('Псалом 151 (дополнительный)')),
    );
    expect(
      rows.indexOf('Псалом 151 (дополнительный)'),
      lessThan(rows.indexOf('psaltir-after')),
    );
  });
}
