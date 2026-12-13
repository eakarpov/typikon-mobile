import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/components/pomyannik_suffix_selector.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/utils/pomyannik_suffix.dart';

void main() {
  test('suffix survives loading, edits, saving and explicit removal', () {
    for (final suffix in commemorationSuffixLabels.keys) {
      final person = Person.fromJson({
        'id': '1',
        'name': 'Анна',
        'commemorationSuffix': suffix,
      });
      expect(person.commemorationSuffix, suffix);
      expect(
        person.copyWith(signature: 'Иванова').toInput()['commemorationSuffix'],
        suffix,
      );
      expect(
        person
            .copyWith(commemorationSuffix: null)
            .toInput()['commemorationSuffix'],
        isNull,
      );
    }
    expect(Person.fromJson({'name': 'Анна'}).commemorationSuffix, isNull);
    expect(
      Person.fromJson({
        'name': 'Анна',
        'commemorationSuffix': 'invalid',
      }).commemorationSuffix,
      isNull,
    );
  });

  testWidgets('radio selection is exclusive and can return to none', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) => PomyannikSuffixSelector(
              value: selected,
              onChanged: (next) => setState(() => selected = next),
            ),
          ),
        ),
      ),
    );
    for (final entry in commemorationSuffixLabels.entries) {
      await tester.tap(find.text(entry.value));
      await tester.pumpAndSettle();
      expect(selected, entry.key);
      expect(
        tester
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        entry.key,
      );
    }
    await tester.tap(find.text('Нет'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(tester.takeException(), isNull);
  });
}
