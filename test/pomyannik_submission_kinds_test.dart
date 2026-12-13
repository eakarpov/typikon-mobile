import 'package:typikon/dto/note_quota.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/pomyannik_note_page.dart';

void main() {
  const all = [
    NoteKindInfo(key: 'sorokoust', label: 'Сорокоуст', about: 'departed'),
    NoteKindInfo(key: 'proskomidia', label: 'Проскомидия', about: 'both'),
    NoteKindInfo(key: 'moleben', label: 'Молебен', about: 'living'),
    NoteKindInfo(key: 'panihida', label: 'Панихида', about: 'departed'),
    NoteKindInfo(key: 'psaltir', label: 'Неусыпаемая Псалтирь', about: 'both'),
    NoteKindInfo(key: 'god', label: 'На год', about: 'departed'),
    NoteKindInfo(key: 'polugodie', label: 'На полгода', about: 'departed'),
  ];
  testWidgets(
    'submission offers only the three service kinds even with a legacy vocabulary',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: PomyannikNotePage(
            null,
            vocabularyLoader: () async => const Vocabulary(noteKinds: all),
            quotaLoader: () async => NoteQuota(
              namesLimit: 20,
              used: 0,
              resetsAt: DateTime.utc(2026, 11, 22, 12),
            ),
            personsLoader: () async => [],
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Проскомидия'), findsOneWidget);
      await t.tap(find.text('Проскомидия'));
      await t.pumpAndSettle();
      for (final label in ['Проскомидия', 'Молебен', 'Панихида'])
        expect(find.text(label), findsWidgets);
      for (final label in [
        'Сорокоуст',
        'Неусыпаемая Псалтирь',
        'На год',
        'На полгода',
      ])
        expect(find.text(label), findsNothing);
      await t.tap(find.text('Панихида').last);
      await t.pumpAndSettle();
      expect(find.text('Панихида'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('unsupported-only vocabulary never selects a disabled kind', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: PomyannikNotePage(
          null,
          vocabularyLoader: () async => Vocabulary(noteKinds: [all.first]),
          quotaLoader: () async => NoteQuota(
            namesLimit: 20,
            used: 0,
            resetsAt: DateTime.utc(2026, 11, 22, 12),
          ),
          personsLoader: () async => [],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Сорокоуст'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(t.takeException(), isNull);
  });
}
