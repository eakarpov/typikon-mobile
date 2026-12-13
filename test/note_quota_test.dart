import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/note_quota.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/pages/pomyannik_note_page.dart';

void main() {
  final reset = DateTime.utc(2026, 11, 22, 12);
  test('quota handles exact limit, lowered policy and Moscow reset label', () {
    final quota = NoteQuota(namesLimit: 20, used: 19, resetsAt: reset);
    expect(quota.exceeds(1), false);
    expect(quota.exceeds(2), true);
    expect(quota.remaining, 1);
    expect(quota.resetLabel, '22.11.2026 в 15:00 МСК');
    expect(NoteQuota(namesLimit: 10, used: 20, resetsAt: reset).remaining, 0);
  });
  testWidgets('chooser shows weekly usage and warning for selected overflow', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: PomyannikNotePage(
          null,
          vocabularyLoader: () async => const Vocabulary(
            noteKinds: [
              NoteKindInfo(
                key: 'proskomidia',
                label: 'Проскомидия',
                about: 'both',
              ),
            ],
          ),
          personsLoader: () async => [const Person(id: '1', name: 'Анна')],
          quotaLoader: () async =>
              NoteQuota(namesLimit: 20, used: 20, resetsAt: reset),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.textContaining('За неделю подано имён: 20 из 20'),
      findsOneWidget,
    );
    await t.tap(find.byType(CheckboxListTile));
    await t.pumpAndSettle();
    expect(find.textContaining('Недельный лимит превышен'), findsOneWidget);
  });
  testWidgets('quota failure offers retry and does not invent an allowance', (
    t,
  ) async {
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: PomyannikNotePage(
          null,
          vocabularyLoader: () async => const Vocabulary(),
          personsLoader: () async => [],
          quotaLoader: () async {
            if (++calls == 1) throw Exception('offline');
            return NoteQuota(namesLimit: 30, used: 7, resetsAt: reset);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Повторить проверку'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('За неделю подано имён: 7 из 30'),
      findsOneWidget,
    );
  });
}
