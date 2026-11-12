import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/pages/pomyannik_page.dart';
import 'package:typikon/dto/pomyannik.dart';

void main() {
  testWidgets(
    'narrow personal book switches to CS and single-name reading without overflow',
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
      expect(find.text('Иванов'), findsOneWidget);
      expect(find.textContaining('иерей болящий Николай'), findsOneWidget);
      await tester.tap(find.text('Просмотр ЦС'));
      await tester.pumpAndSettle();
      expect(find.text('і҆ере́ѧ болящего Никола́ѧ'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 1'), findsOneWidget);
      final next = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Далее'),
      );
      expect(next.onPressed, isNull);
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
    expect(find.text('Корзина помянника'), findsOneWidget);
    await tester.tap(find.text('О здравии'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('О упокоении').last);
    await tester.pumpAndSettle();
    expect(find.text('Восстановить'), findsOneWidget);
    expect(find.text('Чтение'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'общая веб-закладка со всеми именами восстанавливает раздел и имя',
    (tester) async {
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
      await tester.tap(find.text('Чтение'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Мария'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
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
}
