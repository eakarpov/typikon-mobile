import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/pomyannik_person_page.dart';

void main() {
  for (final label in ['Рождение', 'Крещение', 'Преставление']) {
    testWidgets('focused $label field closes safely on cancel', (t) async {
      t.view.physicalSize = const Size(700, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Person? saved;
      await t.pumpWidget(
        MaterialApp(
          home: EditPomyannikPerson(
            person: const Person(
              id: 'p',
              name: 'Анна',
              kind: departed,
              born: '1980',
              baptized: '1981',
              died: '2020',
            ),
            vocabulary: const Vocabulary(),
            groupsLoader: () async => {'groups': <dynamic>[]},
            nameChecker: (_) async => null,
            personSaver: (p) async {
              saved = p;
              return p;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(label));
      await t.pumpAndSettle();
      final input = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.tap(input);
      await t.enterText(input, '2001');
      await t.pump();
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
      await t.tap(find.text('Записать'));
      await t.pumpAndSettle();
      expect(saved?.born, '1980');
      expect(saved?.baptized, '1981');
      expect(saved?.died, '2020');
      expect(t.takeException(), isNull);
    });
  }
}
