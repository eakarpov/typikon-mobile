import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/pomyannik_person_page.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  test('manual forms round trip and can be cleared', () {
    final p = Person.fromJson({
      'id': '1',
      'name': 'Луна',
      'manualGenitive': 'Луны',
      'manualDative': 'Луне',
      'slavonic': {
        'source': 'manual',
        'genitive': 'Луны',
        'hasParadigm': false,
      },
    });
    expect(p.hasNameParadigm, isFalse);
    expect(p.copyWith(signature: 'А').toInput()['manualDative'], 'Луне');
    expect(
      p.copyWith(manualGenitive: null).toInput()['manualGenitive'],
      isNull,
    );
    expect(
      Person.fromJson({
        'slavonic': {'source': 'lexicon', 'hasParadigm': true},
      }).hasNameParadigm,
      isTrue,
    );
  });

  for (final recognized in [false, true]) {
    testWidgets('editor order and fallback fields: recognized $recognized', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Person? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: EditPomyannikPerson(
            person: Person(id: '1', name: 'Луна', hasNameParadigm: recognized),
            vocabulary: const Vocabulary(),
            groupsLoader: () async => {
              'groups': [
                {'id': 'g', 'name': 'Семья'},
              ],
            },
            personSaver: (p) async {
              saved = p;
              return p;
            },
            nameChecker: (_) async => const NameCheck(
              name: 'Мария',
              status: 'known',
              hasNameParadigm: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(field('Имя')).dy,
        lessThan(tester.getTopLeft(field('Подпись для себя')).dy),
      );
      expect(
        tester.getTopLeft(field('Подпись для себя')).dy,
        lessThan(tester.getTopLeft(find.text('Группы · не более десяти')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Группы · не более десяти')).dy,
        lessThan(tester.getTopLeft(field('Кем приходится')).dy),
      );
      expect(
        tester.getTopLeft(field('Кем приходится')).dy,
        lessThan(tester.getTopLeft(field('Имя наречения')).dy),
      );
      expect(
        tester.getTopLeft(field('Имя наречения')).dy,
        lessThan(tester.getTopLeft(find.text('Рождение')).dy),
      );
      expect(
        field('Родительный падеж (вручную)'),
        recognized ? findsNothing : findsOneWidget,
      );
      expect(
        field('Дательный падеж (вручную)'),
        recognized ? findsNothing : findsOneWidget,
      );
      if (!recognized) {
        await tester.enterText(field('Родительный падеж (вручную)'), 'Луны');
        await tester.enterText(field('Дательный падеж (вручную)'), 'Луне');
        await tester.tap(find.text('Записать'));
        await tester.pumpAndSettle();
        expect(saved!.manualGenitive, 'Луны');
        expect(saved!.manualDative, 'Луне');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('recognizing a changed name hides stale manual forms', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Person? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: EditPomyannikPerson(
          person: const Person(
            id: '1',
            name: 'Луна',
            manualGenitive: 'Луны',
            manualDative: 'Луне',
          ),
          vocabulary: const Vocabulary(),
          groupsLoader: () async => {'groups': []},
          personSaver: (p) async {
            saved = p;
            return p;
          },
          nameChecker: (_) async => const NameCheck(
            name: 'Мария',
            status: 'known',
            hasNameParadigm: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(field('Имя'), 'Мария');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(field('Родительный падеж (вручную)'), findsNothing);
    await tester.tap(find.text('Записать'));
    await tester.pumpAndSettle();
    expect(saved!.manualGenitive, isNull);
    expect(saved!.manualDative, isNull);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'saved personal signature leads the auxiliary fields in its card',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      Person? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: EditPomyannikPerson(
            person: const Person(
              id: '1',
              name: 'Анна',
              relation: 'сестра',
              hasNameParadigm: true,
            ),
            vocabulary: const Vocabulary(),
            groupsLoader: () async => {'groups': []},
            personSaver: (person) async {
              saved = Person.fromJson({'id': person.id, ...person.toInput()});
              return saved!;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        field('Подпись для себя'),
        'Иванова · университет',
      );
      await tester.tap(find.text('Записать'));
      await tester.pumpAndSettle();
      expect(saved!.signature, 'Иванова · университет');
      Future<void> showCard(Person person) => tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('signature-card'),
          home: Scaffold(
            body: PomyannikPersonDetails(
              card: PersonCard(on: '2026-11-14', person: person),
              vocabulary: const Vocabulary(),
              onReminderChanged: () {},
            ),
          ),
        ),
      );
      await showCard(saved!);
      await tester.pumpAndSettle();
      expect(find.text('Иванова · университет · сестра'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Иванова · университет · сестра')).dy,
        greaterThan(tester.getTopLeft(find.text('Анна')).dy),
      );
      await showCard(saved!.copyWith(signature: null));
      await tester.pumpAndSettle();
      expect(find.text('Иванова · университет · сестра'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
