import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/domain/pomyannik_age.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/pomyannik_import_page.dart';
import 'package:typikon/pages/pomyannik_page.dart';
import 'package:typikon/pages/pomyannik_person_page.dart';
import 'package:typikon/pages/commemoration_settings_page.dart';
import 'package:typikon/utils/commemoration_day.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('возрастные границы и возраст усопшего на день преставления', () {
    const p = Person(id: '1', name: 'Иоанн', sex: 'm', born: '2019-11-14');
    expect(p.activeRanksOn(DateTime.utc(2026, 11, 13)), ['mladenets']);
    expect(p.activeRanksOn(DateTime.utc(2026, 11, 14)), ['otrok']);
    expect(
      p.copyWith(rank: 'otrok').activeRanksOn(DateTime.utc(2033, 11, 14)),
      isEmpty,
    );
    expect(p.copyWith(sex: 'f').activeRanksOn(DateTime.utc(2026, 11, 14)), [
      'otrokovitsa',
    ]);
    expect(
      p
          .copyWith(kind: departed, died: '2021-11-14')
          .activeRanksOn(DateTime.utc(2099, 11, 14)),
      ['mladenets'],
    );
    expect(
      const Person(
        id: '1',
        name: 'Иоанн',
        sex: 'm',
        rank: 'otrok',
        kind: departed,
      ).activeRanks,
      ['otrok'],
    );
    expect(ageRankSuitsSex('otrok', 'f'), isFalse);
    expect(lifeDatesError('2025', '2020', departed), isNotNull);
    expect(lifeDatesError('2026-11-14', '2020-01-01', departed), isNotNull);
  });
  test('вчерашняя плавающая порция не выдаётся за сегодняшнюю без сети', () {
    final day = DateTime.utc(2026, 11, 15);
    expect(
      currentCommemorationSnapshot({
        'selection': {
          'daily': {'size': 10},
        },
        'day': '2026-11-14',
      }, now: day),
      isFalse,
    );
    expect(
      currentCommemorationSnapshot({
        'rotating': true,
        'day': '2026-11-15',
      }, now: day),
      isTrue,
    );
    expect(
      currentCommemorationSnapshot({
        'rotating': false,
        'day': '2026-11-14',
      }, now: day),
      isTrue,
    );
    expect(commemorationDay(DateTime.utc(2026, 11, 14, 22)), '2026-11-15');
  });
  for (final grouped in [false, true])
    testWidgets(
      'импорт сразу ${grouped ? 'в выбранную группу' : 'без группы'}',
      (t) async {
        List<Map<String, dynamic>>? written;
        await t.pumpWidget(
          MaterialApp(
            home: PomyannikImportPage(
              kind: living,
              vocabulary: const Vocabulary(),
              groupsLoader: () async => {
                'groups': [
                  {'id': 'a', 'name': 'Семья'},
                ],
              },
              writer: (rows) async {
                written = rows;
              },
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Иоанн\nЛидия');
        await t.tap(find.text('Разобрать'));
        await t.pumpAndSettle();
        if (grouped) {
          await t.ensureVisible(find.byType(DropdownButtonFormField<String?>));
          await t.pumpAndSettle();
          await t.tap(find.text('Без группы'));
          await t.pumpAndSettle();
          await t.tap(find.text('Семья').last);
          await t.pumpAndSettle();
        }
        await t.tap(find.text('Вписать 2'));
        await t.pumpAndSettle();
        expect(written, hasLength(2));
        for (final p in written!)
          expect(p['groups'], grouped ? ['a'] : isEmpty);
      },
    );
  for (final removeNames in [false, true])
    testWidgets('удаление группы передаёт флаг имён $removeNames', (t) async {
      Map<String, dynamic>? request;
      var exists = true;
      await t.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'groups': exists
                  ? [
                      {'id': 'a', 'name': 'Семья'},
                    ]
                  : [],
              'items': [
                {
                  'id': '1',
                  'name': 'Иоанн',
                  'groups': exists ? ['a'] : [],
                },
              ],
              'settings': {},
            },
            vocabularyLoader: () async => const Vocabulary(),
            groupDeleter: (id, remove) async {
              request = {'id': id, 'remove': remove};
              exists = false;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить группу'));
      await t.pumpAndSettle();
      if (removeNames) {
        await t.tap(find.byType(CheckboxListTile));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('Удалить'));
      await t.pumpAndSettle();
      expect(request, {'id': 'a', 'remove': removeNames});
    });
  testWidgets('настройка порции сохраняется отдельно для места чтения', (
    t,
  ) async {
    var settings = {
      for (final place in commemorationPlaces.keys)
        place: <String, dynamic>{
          'mode': place == 'psalter-1' ? 'living' : 'none',
        },
    };
    final changes = <Map<String, dynamic>>[];
    await t.pumpWidget(
      MaterialApp(
        home: CommemorationSettingsPage(
          loader: () async => {'settings': settings, 'groups': []},
          saver: (place, choice) async {
            changes.add({'place': place, ...choice});
            settings = {...settings, place: choice};
            return {'settings': settings};
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    expect(changes.last['place'], 'psalter-1');
    expect((changes.last['daily'] as Map)['size'], 10);
    final field = find.byType(TextFormField).first;
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    await t.enterText(field, '5');
    await t.ensureVisible(find.text('Применить порцию с сегодняшнего дня'));
    await t.pumpAndSettle();
    await t.tap(find.text('Применить порцию с сегодняшнего дня'));
    await t.pumpAndSettle();
    expect((changes.last['daily'] as Map)['size'], 5);
    expect(settings['psalter-2']!['mode'], 'none');
  });
  testWidgets(
    'ручная возрастная помета без даты подсвечивается, варианты зависят от пола',
    (t) async {
      t.view.physicalSize = const Size(600, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: EditPomyannikPerson(
            person: const Person(
              id: '1',
              name: 'Иоанн',
              sex: 'm',
              rank: 'otrok',
            ),
            vocabulary: const Vocabulary(
              ranks: [
                RankInfo(
                  key: 'mladenets',
                  masculine: RankForm(label: 'младенец', genitive: 'младенца'),
                ),
                RankInfo(
                  key: 'otrok',
                  masculine: RankForm(label: 'отрок', genitive: 'отрока'),
                ),
                RankInfo(
                  key: 'otrokovitsa',
                  masculine: RankForm(
                    label: 'отроковица',
                    genitive: 'отроковицы',
                  ),
                ),
              ],
            ),
            groupsLoader: () async => {'groups': []},
            nameChecker: (_) async =>
                const NameCheck(name: 'Иоанн', status: 'known'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Для проверки возрастной пометы'),
        findsOneWidget,
      );
      await t.tap(find.text('отрок').first);
      await t.pumpAndSettle();
      expect(find.text('отроковица'), findsNothing);
    },
  );
}
