import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:redux/redux.dart';
import 'package:typikon/components/day_reading.dart';
import 'package:typikon/dto/calendar.dart';
import 'package:typikon/dto/day.dart';
import 'package:typikon/pages/days_page.dart';
import 'package:typikon/store/index.dart';
import 'package:typikon/store/rootReducer.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/release_260/$name.json').readAsStringSync());

void main() {
  test('календарь сохраняет назначения, порядок частей и ссылки на памяти', () {
    final day = CalendarDay.fromJson(fixture('dec10'));
    final apostle = day.readings.firstWhere(
      (section) => section.slot == 'apostleLiturgy',
    );
    expect(apostle.items.map((item) => item.details.assignment!.kind), [
      'regular',
      'saint',
      'saint',
    ]);
    expect(apostle.items[1].details.assignment!.label, endsWith('под зачало'));
    expect(
      day.memoryReadings['mineya-11-27-1']!.map((reading) => reading.label),
      ['Евр 320', 'Лк 54'],
    );
    expect(day.textIds, isNotEmpty);

    final shifted = CalendarDay.fromJson(fixture('dec17'));
    final shiftedApostle = shifted.readings.firstWhere(
      (section) => section.slot == 'apostleLiturgy',
    );
    expect(
      shiftedApostle.items[1].details.assignment!.label,
      'Рядовое за 18.12.2026 · под зачало',
    );

    final dayWithComposite = CalendarDay.fromJson(fixture('compound'));
    final composite = dayWithComposite.readings
        .firstWhere((section) => section.slot == 'gospelLiturgy')
        .items
        .last
        .pericope!;
    expect(composite.targets.map((part) => part.bookSlug), [
      'matfeya',
      'luki',
      'matfeya',
      'ioanna',
      'matfeya',
    ]);
    expect(
      composite.verses.map((verse) => verse.bookSlug),
      containsAll(['matfeya', 'luki', 'ioanna']),
    );
    expect(composite.versification, 'sla-lxx');
  });

  test('сквозные чтения различают заданную главу и продолжение книги', () {
    final opening = DayTexts.fromJson(fixture('antipascha'));
    final continuing = DayTexts.fromJson(fixture('acts-continuation'));
    final first = opening.readings
        .firstWhere((section) => section.slot == 'vigil')
        .items
        .first;
    final next = continuing.readings
        .firstWhere((section) => section.slot == 'vigil')
        .items
        .first;
    expect(first.details.continuous?.fromChapter, 1);
    expect(next.details.continuous?.fromChapter, isNull);
    expect(next.details.continuous?.bookSlug, 'deyaniya');
    expect(next.isVisible, isTrue);
  });

  testWidgets('составное зачало открывает выбранный отрывок в его книге', (
    tester,
  ) async {
    final day = CalendarDay.fromJson(fixture('compound'));
    final composite = day.readings
        .firstWhere((section) => section.slot == 'gospelLiturgy')
        .items
        .last
        .pericope!;
    Object? opened;
    await tester.pumpWidget(
      StoreProvider<AppState>(
        store: Store<AppState>(appReducer, initialState: AppState.init()),
        child: MaterialApp(
          routes: {
            '/bible': (context) {
              opened = ModalRoute.of(context)?.settings.arguments;
              return const Scaffold();
            },
          },
          home: Scaffold(
            body: SingleChildScrollView(
              child: DayPericopeView(pericope: composite),
            ),
          ),
        ),
      ),
    );
    final lucas = find.textContaining('Отрывок 2');
    await tester.ensureVisible(lucas);
    await tester.tap(lucas);
    await tester.pumpAndSettle();
    expect(opened, 'luki/23#23:39-23:43');
  });

  testWidgets(
    'два одинаковых заголовка и повторы текста имеют отдельные якоря',
    (tester) async {
      final day = DayTexts.fromJson({
        'name': 'Проверочный день',
        'readings': [
          for (final slot in ['new-slot', 'another-slot'])
            {
              'slot': slot,
              'title': 'Заголовок с портала',
              'items': [
                for (final statia in [1, 2])
                  {
                    'statia': statia,
                    'text': {
                      'id': 'same-text',
                      'name': 'Одно чтение',
                      'content': 'Слова[Статия 2]Вторая часть',
                    },
                  },
              ],
            },
        ],
      });
      await tester.pumpWidget(
        StoreProvider<AppState>(
          store: Store<AppState>(appReducer, initialState: AppState.init()),
          child: MaterialApp(
            home: DaysPage(null, id: 'check', loadDay: (_) async => day),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Заголовок с портала'), findsNWidgets(2));
      expect(find.text('Одно чтение'), findsNWidgets(4));
      expect(find.text('Статия 2 из 2'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Оглавление'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
