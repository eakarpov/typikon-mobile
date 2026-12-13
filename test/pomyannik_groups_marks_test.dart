import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/utils/pomyannik_order.dart';
import 'package:typikon/pages/pomyannik_page.dart';
import 'package:typikon/pages/pomyannik_group_order_page.dart';
import 'package:typikon/pages/pomyannik_person_page.dart';

void main() {
  test(
    'приоритет первой подходящей группы выше порядка имён, повторов нет',
    () {
      const persons = [
        Person(id: 'n', name: 'Без группы'),
        Person(id: 'f', name: 'Семья', groups: ['a']),
        Person(id: 'both', name: 'Обе', groups: ['a', 'b']),
        Person(id: 'p', name: 'Священник', groups: ['b']),
      ];
      final sorted = prioritizePomyannik(persons, ['b', 'a']);
      expect(sorted.map((p) => p.id), ['both', 'p', 'f', 'n']);
      expect(sorted.map((p) => p.id).toSet().length, 4);
      expect(
        persons
            .where((p) => pomyannikGroupMatches(p, ungroupedPomyannik))
            .map((p) => p.id),
        ['n'],
      );
    },
  );
  test(
    'новопреставленный заменяет сохранённую временную помету до 40-го дня',
    () {
      const person = Person(
        id: '1',
        name: 'Иоанн',
        kind: departed,
        rank: 'ierey',
        mark: 'ubiennyy',
        died: '2026-11-01',
      );
      expect(person.activeRanksOn(DateTime.utc(2026, 11, 1)), [
        'ierey',
        'novoprestavlennyy',
      ]);
      expect(person.activeRanksOn(DateTime.utc(2026, 12, 10)), [
        'ierey',
        'novoprestavlennyy',
      ]);
      expect(person.activeRanksOn(DateTime.utc(2026, 12, 11)), [
        'ierey',
        'ubiennyy',
      ]);
      expect(
        person
            .copyWith(mark: 'prisnopamyatnyy', rankUntil: '2026-11-30')
            .activeRanksOn(DateTime.utc(2026, 12, 11)),
        ['ierey'],
      );
      for (final mark in [
        'bolyashchiy',
        'tyazhkobolyashchiy',
        'uchashchiysya',
        'puteshestvuyushchiy',
        'zaklyuchennyy',
      ]) {
        expect(
          Person(
            id: '1',
            name: 'Имя',
            mark: mark,
          ).activeRanksOn(DateTime.utc(2026, 11, 14)),
          [mark],
        );
        expect(
          Person(
            id: '1',
            name: 'Имя',
            kind: departed,
            mark: mark,
          ).activeRanksOn(DateTime.utc(2026, 11, 14)),
          isEmpty,
        );
      }
      expect(
        const Person(id: '1', name: 'Имя', mark: 'ubiennyy').activeRanks,
        isEmpty,
      );
      for (final kind in [living, departed])
        expect(
          Person(
            id: '1',
            name: 'Имя',
            kind: kind,
            mark: 'prisnopamyatnyy',
          ).activeRanks,
          ['prisnopamyatnyy'],
        );
    },
  );
  testWidgets('без группы применяется и к списку, и к чтению ЦС', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'groups': [
              {'id': 'b', 'name': 'Священство'},
              {'id': 'a', 'name': 'Семья'},
            ],
            'items': [
              {'id': '1', 'name': 'Безымянный', 'groups': []},
              {
                'id': '2',
                'name': 'Николай',
                'groups': ['a', 'b'],
              },
            ],
            'settings': {},
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Все группы'));
    await t.pumpAndSettle();
    await t.tap(find.text('Без группы').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Безымянный'), findsWidgets);
    expect(find.textContaining('Николай'), findsNothing);
    await t.tap(find.byTooltip('Просмотр ЦС'));
    await t.pumpAndSettle();
    expect(find.textContaining('Безымянный'), findsWidgets);
    expect(find.textContaining('Николай'), findsNothing);
  });
  testWidgets(
    'порядок групп меняется кнопками выше/ниже и передаётся для сохранения',
    (t) async {
      List<String>? saved;
      await t.pumpWidget(
        MaterialApp(
          home: PomyannikGroupOrderPage(
            groups: const {'a': 'Семья', 'b': 'Священство'},
            saver: (ids) async {
              saved = [...ids];
            },
          ),
        ),
      );
      await t.tap(find.byTooltip('Выше').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(saved, ['b', 'a']);
    },
  );
  for (final kind in [living, departed])
    testWidgets('редактор $kind: преставление и подпись сорокоуста', (t) async {
      t.view.physicalSize = const Size(600, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: EditPomyannikPerson(
            person: Person(id: '1', name: 'Иоанн', kind: kind),
            vocabulary: const Vocabulary(),
            groupsLoader: () async => {'groups': []},
            nameChecker: (_) async =>
                const NameCheck(name: "Иоанн", status: "known"),
            personSaver: (p) async => p,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Преставление'),
        kind == living ? findsNothing : findsOneWidget,
      );
      expect(
        find.text(
          kind == living
              ? 'Сорокоуст о здравии начат'
              : 'Сорокоуст о упокоении начат',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Со дня заказа, а не со дня преставления'),
        kind == living ? findsNothing : findsOneWidget,
      );
    });
}
