import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/pages/pomyannik_page.dart';
import 'package:typikon/dto/pomyannik.dart';

void main() {
  testWidgets(
    'narrow personal book switches to CS and focused reading without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': [
                {
                  'id': '1234567890abcdef12345678',
                  'name': 'Николай',
                  'rank': 'ierey',
                  'mark': 'bolyashchiy',
                  'signature': 'Иванов',
                  'slavonic': {'genitive': 'Никола́ѧ', 'source': 'lexicon'},
                },
              ],
              'settings': {'showSignatures': true},
            },
            vocabularyLoader: () async => const Vocabulary(
              ranks: [
                RankInfo(
                  key: 'ierey',
                  masculine: RankForm(
                    label: 'иерей',
                    genitive: 'иерея',
                    cs: 'і҆ере́ѧ',
                  ),
                ),
                RankInfo(
                  key: 'bolyashchiy',
                  masculine: RankForm(label: 'болящий', genitive: 'болящего'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppBar>(find.byType(AppBar)).title, isNull);
      expect(find.byTooltip('Просмотр ЦС'), findsOneWidget);
      expect(find.text('Иванов'), findsOneWidget);
      expect(find.textContaining('иерей болящий Николай'), findsOneWidget);
      await tester.tap(find.byTooltip('Просмотр ЦС'));
      await tester.pumpAndSettle();
      expect(find.text('і҆ере́ѧ болящего Никола́ѧ'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(SegmentedButton<String>), findsNothing);
      expect(find.byType(IconButton), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Назад'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Вперёд'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.byTooltip('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      final next = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Вперёд'),
      );
      expect(next.onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Просмотр ЦС'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('basket exposes recovery and hides print and read tools', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (trash) async => {
            'items': trash
                ? [
                    {'id': '1', 'name': 'Мария', 'kind': 'departed'},
                  ]
                : [],
            'settings': {},
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Корзина'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppBar>(find.byType(AppBar)).title, isNull);
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);
    await tester.tap(find.text('О здравии'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('О упокоении').last);
    await tester.pumpAndSettle();
    expect(find.text('Восстановить'), findsOneWidget);
    expect(find.text('Чтение'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('закладка другого раздела не меняет выбранный раздел', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'items': [
              {'id': '1', 'name': 'Николай', 'kind': 'living'},
              {'id': '2', 'name': 'Мария', 'kind': 'departed'},
            ],
            'settings': {
              'readingPlace': {'personId': '2', 'group': '', 'kind': 'all'},
            },
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Чтение'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Мария'), findsNothing);
    expect(find.text('Николай'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('фильтр группы показывает название и передаёт ID', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'items': [
              {
                'id': '1',
                'name': 'Николай',
                'groups': ['aaaaaaaaaaaaaaaaaaaaaaaa'],
                'groupNames': ['Родные, друзья'],
              },
            ],
            'groups': [
              {'id': 'aaaaaaaaaaaaaaaaaaaaaaaa', 'name': 'Родные, друзья'},
              {'id': 'bbbbbbbbbbbbbbbbbbbbbbbb', 'name': 'Пустая'},
            ],
            'settings': {},
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('aaaaaaaaaaaaaaaaaaaaaaaa'), findsNothing);
    await tester.tap(find.text('Все группы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пустая').last);
    await tester.pumpAndSettle();
    expect(find.text('Николай'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('чтение показывает предыдущее, текущее и следующее имя', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'items': [
              {'id': '1', 'name': 'Анна'},
              {'id': '2', 'name': 'Мария'},
              {'id': '3', 'name': 'Елена'},
            ],
            'settings': {
              'readingPlace': {'personId': '2', 'group': '', 'kind': 'living'},
            },
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Чтение'));
    await tester.pumpAndSettle();
    final previous = tester.widget<Text>(find.text('Анна')),
        current = tester.widget<Text>(find.text('Мария')),
        next = tester.widget<Text>(find.text('Елена'));
    expect(previous.style!.fontSize, lessThan(current.style!.fontSize!));
    expect(previous.style!.color, Colors.grey);
    expect(next.style!.color, Colors.grey);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('просмотр ЦС листается нижними кнопками на экран', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'items': List.generate(40, (i) => {'id': '$i', 'name': 'Имя $i'}),
            'settings': {},
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Просмотр ЦС'));
    await tester.pumpAndSettle();
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    expect(scroll.offset, 0);
    await tester.tap(find.widgetWithText(TextButton, 'Вперёд'));
    await tester.pumpAndSettle();
    expect(scroll.offset, closeTo(scroll.position.viewportDimension, 1));
    await tester.tap(find.widgetWithText(TextButton, 'Назад'));
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'похожие записи совпадают по имени, церковному имени, подписи и родству',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': [
                {
                  'id': '1',
                  'name': 'Юрий',
                  'churchName': 'Георгий',
                  'signature': 'Иванов',
                  'relation': 'друг',
                },
                {
                  'id': '2',
                  'name': 'Юрий',
                  'churchName': 'Георгий',
                  'signature': 'Петров',
                  'relation': 'друг',
                },
                {
                  'id': '3',
                  'name': 'Юрий',
                  'churchName': 'Юрий',
                  'signature': 'Иванов',
                  'relation': 'друг',
                },
                {
                  'id': '4',
                  'name': 'Юрий',
                  'churchName': 'Георгий',
                  'signature': 'Иванов',
                  'relation': 'брат',
                },
                {
                  'id': '5',
                  'name': 'Георгий',
                  'churchName': 'Георгий',
                  'signature': 'Иванов',
                  'relation': 'друг',
                },
                {
                  'id': '6',
                  'name': ' юрий ',
                  'churchName': 'Георгий',
                  'signature': 'Иванов',
                  'relation': 'друг',
                },
              ],
              'settings': {},
            },
            vocabularyLoader: () async => const Vocabulary(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final marked = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').contains('Есть похожая запись'),
      );
      expect(marked, findsNWidgets(2));
      expect(find.text('Петров · друг'), findsOneWidget);
      expect(find.text('Иванов · брат'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'оба режима сохраняют группу, сброс сохраняет первое имя, текущее имя остаётся в центре',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final saved = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': [
                {
                  'id': 'outside',
                  'name': 'Николай',
                  'groups': ['other'],
                },
                {
                  'id': '1',
                  'name': 'Анна',
                  'groups': ['family'],
                },
                {
                  'id': '2',
                  'name': 'Мария',
                  'groups': ['family'],
                  'signature':
                      'Длинная подпись, которая переносится на несколько строк',
                },
                {
                  'id': '3',
                  'name': 'Елена',
                  'groups': ['family'],
                },
              ],
              'groups': [
                {'id': 'family', 'name': 'Родные'},
                {'id': 'other', 'name': 'Другие'},
              ],
              'settings': {
                'readingPlace': {
                  'personId': '2',
                  'group': 'other',
                  'kind': 'all',
                },
              },
            },
            vocabularyLoader: () async => const Vocabulary(),
            readingPlaceSaver: (place) async {
              saved.add(place);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Все группы'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Родные').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Просмотр ЦС'));
      await tester.pumpAndSettle();
      expect(find.text('Николай'), findsNothing);
      expect(find.byType(ListTile), findsNWidgets(3));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('Николай'), findsNothing);
      final centerSlot = find.byKey(const ValueKey('current'));
      final center = tester.getCenter(centerSlot).dy;
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      final bodyCenter = tester.getCenter(find.byWidget(scaffold.body!)).dy;
      expect(center, closeTo(bodyCenter, 1));
      expect(tester.getCenter(centerSlot).dx, closeTo(195, 1));
      await tester.tap(find.byTooltip('С начала'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      expect(saved.single, {
        'personId': '1',
        'group': 'family',
        'kind': 'living',
      });
      expect(tester.getCenter(centerSlot).dy, closeTo(center, 1));
      final reset = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.first_page),
      );
      expect(reset.onPressed, isNull);
      await tester.tap(find.widgetWithText(TextButton, 'Вперёд'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(tester.getCenter(centerSlot).dy, closeTo(center, 1));
      await tester.tap(find.widgetWithText(TextButton, 'Вперёд'));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      expect(tester.getCenter(centerSlot).dy, closeTo(center, 1));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byType(DropdownButton<String>).last,
            )
            .value,
        'family',
      );
      await tester.tap(find.byTooltip('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final selectedKind in [living, departed]) {
    for (final useGroup in [false, true]) {
      testWidgets('добавление: $selectedKind, группа $useGroup', (
        tester,
      ) async {
        final added = <Map<String, dynamic>>[];
        await tester.pumpWidget(
          MaterialApp(
            home: PomyannikPage(
              null,
              bookLoader: (_) async => {
                'items': added.map((p) => {'id': '1', ...p}).toList(),
                'groups': [
                  {'id': 'family', 'name': 'Родные'},
                ],
                'settings': {},
              },
              vocabularyLoader: () async => const Vocabulary(),
              nameChecker: (_) async => null,
              personAdder: (items) async {
                added.addAll(items);
                return [];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (selectedKind == departed) {
          await tester.tap(find.text('О здравии'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('О упокоении').last);
          await tester.pumpAndSettle();
        }
        if (useGroup) {
          await tester.tap(find.text('Все группы'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Родные').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Анна',
        );
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();
        expect(added.single, {
          'name': 'Анна',
          'kind': selectedKind,
          if (useGroup) 'groups': ['family'],
        });
        expect(find.text('Анна'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('ЦС просмотр и чтение добавляют придыхание имени', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PomyannikPage(
          null,
          bookLoader: (_) async => {
            'items': [
              {
                'id': '1',
                'name': 'Анна',
                'slavonic': {'genitive': 'А́нны', 'source': 'lexicon'},
              },
            ],
            'settings': {},
          },
          vocabularyLoader: () async => const Vocabulary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Просмотр ЦС'));
    await tester.pumpAndSettle();
    expect(find.text('А҆́нны'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Чтение'));
    await tester.pumpAndSettle();
    expect(find.text('А҆́нны'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final metadata in <Map<String, dynamic>>[
    {},
    {'signature': 'Иванова'},
    {'churchName': 'Анна'},
    {'churchName': 'Иоанна'},
    {'relation': 'сестра'},
    {'signature': 'Иванова', 'relation': 'сестра', 'churchName': 'Анна'},
    {'signature': ' ', 'relation': '', 'churchName': null},
  ]) {
    testWidgets(
      'добавление предупреждает только о совпадении четырёх полей: $metadata',
      (tester) async {
        final added = <Map<String, dynamic>>[];
        await tester.pumpWidget(
          MaterialApp(
            home: PomyannikPage(
              null,
              bookLoader: (_) async => {
                'items': [
                  {'id': '1', 'name': 'Анна', ...metadata},
                ],
                'settings': {},
              },
              vocabularyLoader: () async => const Vocabulary(),
              nameChecker: (_) async => null,
              personAdder: (items) async {
                added.addAll(items);
                return [];
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Анна',
        );
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();
        final isBare = metadata.values.every(
          (v) => v == null || (v as String).trim().isEmpty,
        );
        expect(
          find.textContaining('Похожее имя уже есть'),
          isBare ? findsOneWidget : findsNothing,
        );
        if (isBare) {
          expect(added, isEmpty);
          await tester.tap(find.text('Отмена'));
          await tester.pumpAndSettle();
        } else {
          expect(added.single['name'], 'Анна');
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final entry in {
    'kinsfolk': 'со сро́дники',
    'child': 'со ча́домъ',
    'children': 'со ча́ды',
  }.entries) {
    testWidgets('приписка после имени в обоих режимах: ${entry.key}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': [
                {
                  'id': '1',
                  'name': 'Анна',
                  'rank': 'episkop',
                  'commemorationSuffix': entry.key,
                  'slavonic': {'genitive': 'Анны', 'source': 'lexicon'},
                },
              ],
              'settings': {},
            },
            vocabularyLoader: () async => const Vocabulary(
              ranks: [
                RankInfo(
                  key: 'episkop',
                  masculine: RankForm(
                    label: 'епископ',
                    genitive: 'епископа',
                    cs: 'є҆пі́скопа',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Просмотр ЦС'));
      await tester.pumpAndSettle();
      expect(find.text('є҆пі́скопа А҆нны ${entry.value}'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('є҆пі́скопа А҆нны ${entry.value}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'record metadata keeps the signature first even when reading signatures are hidden',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: PomyannikPage(
            null,
            bookLoader: (_) async => {
              'items': [
                {
                  'id': '1',
                  'name': 'Анна',
                  'signature': 'Иванова',
                  'relation': 'сестра',
                  'groupNames': ['Семья'],
                },
              ],
              'settings': {'showSignatures': false},
            },
            vocabularyLoader: () async => const Vocabulary(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Иванова · сестра · Семья'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
