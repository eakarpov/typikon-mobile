import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/components/note_sheet.dart';
import 'package:typikon/components/note_submission_status.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/dto/priest.dart';
import 'priest_flow_test.dart' show FakePriestRepository, cabinet;

class PhasesRepository extends FakePriestRepository {
  String phase = 'living', mode = 'batch', kind = 'proskomidia';
  int advances = 0, partsMarked = 0;
  bool loseAdvanceResponse = false;
  final expiry = DateTime.now().add(const Duration(hours: 1));
  List<Zapiska> cards = [card('mixed', 'living'), card('mixed', 'departed')];
  List<Zapiska> free = [card('extra', 'living'), card('extra', 'departed')];
  final Set<String> extraParents = {};
  static Zapiska card(String id, String part, {DateTime? readAt}) => Zapiska(
    id: id,
    kind: 'proskomidia',
    part: part,
    namesCount: 1,
    readAt: readAt,
    names: [
      NoteName(
        name: part == 'living' ? 'Анна' : 'Пётр',
        slavonic: part == 'living' ? 'А҆́нны' : 'Петра',
        kind: part,
        slavonicSource: 'lexicon',
      ),
    ],
  );
  @override
  Future<List<PriestServiceQueue>> queue() async {
    if (failQueue) throw Exception('Нет подключения');
    return [
      PriestServiceQueue(
        settings: PriestServiceSettings(
          id: 'service',
          kind: kind,
          status: status,
          enabled: true,
          startsAt: DateTime.now().add(const Duration(hours: 2)),
          flowVersion: 2,
          readingPhase: phase,
          readingMode: mode,
          expiresAt: expiry,
          acceptedNames: 2,
        ),
        notes: List.of(cards),
        extraIds: Set.of(extraParents),
        waitingNotesByPhase: {
          for (final p in ['living', 'departed'])
            p: free.where((n) => n.part == p).length,
        },
        waitingNamesByPhase: {
          for (final p in ['living', 'departed'])
            p: free.where((n) => n.part == p).length,
        },
      ),
    ];
  }

  @override
  Future<void> startService(String id) async {
    status = 'reading';
    phase = kind == 'panihida' ? 'departed' : 'living';
    mode = 'batch';
    started++;
  }

  @override
  Future<void> markRead(String id) =>
      throw StateError('A part must be specified');
  @override
  Future<void> markPartRead(String id, String part) async {
    if (failMark) throw Exception('Не удалось сохранить отметку');
    if (part != phase) throw StateError('Wrong phase');
    partsMarked++;
    cards = [
      for (final n in cards)
        n.id == id && n.part == part
            ? card(id, part, readAt: DateTime.now())
            : n,
    ];
  }

  @override
  Future<String?> takeExtra(String id) async {
    mode = 'extra';
    taken++;
    final existing = cards
        .where(
          (n) => extraParents.contains(n.id) && n.part == phase && n.unread,
        )
        .firstOrNull;
    if (existing != null) return existing.id;
    final next = free.where((n) => n.part == phase).firstOrNull;
    if (next == null) return null;
    cards.addAll(free.where((n) => n.id == next.id));
    extraParents.add(next.id);
    free.removeWhere((n) => n.id == next.id);
    return next.id;
  }

  @override
  Future<void> advancePhase(String id) async {
    if (phase == 'departed') return;
    if (cards.any((n) => n.part == 'living' && n.unread && !n.swept))
      throw StateError('Unread living cards');
    phase = 'departed';
    mode = 'batch';
    advances++;
    if (loseAdvanceResponse) throw Exception('Ответ потерян');
  }

  @override
  Future<void> finishService(String id) async {
    if (kind == 'proskomidia' && phase == 'living')
      throw StateError('Must advance first');
    finished++;
    status = 'finished';
  }
}

void expectOnlyPart(WidgetTester t, String phase) {
  final sheet = t.widget<NoteSheetView>(find.byType(NoteSheetView));
  expect(sheet.sheet.names.every((n) => n.kind == phase), true);
  expect(find.byType(DropdownButtonFormField<String>), findsNothing);
}

void main() {
  testWidgets(
    'one chain offers extras twice and mixed parts never read together',
    (t) async {
      final r = PhasesRepository();
      await cabinet(t, r);
      expect(find.textContaining('О здравии ·'), findsOneWidget);
      expect(find.textContaining('Об упокоении ·'), findsOneWidget);
      await t.tap(find.text('Начать поминовение'));
      await t.pumpAndSettle();
      expectOnlyPart(t, 'living');
      expect(find.text('Закончить поминовение'), findsNothing);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(
        r.cards
            .firstWhere((n) => n.id == 'mixed' && n.part == 'departed')
            .unread,
        true,
      );
      expect(find.text('Продолжить поминовение'), findsOneWidget);
      expect(find.text('Перейти к усопшим'), findsOneWidget);
      await t.tap(find.text('Продолжить поминовение'));
      await t.pumpAndSettle();
      expectOnlyPart(t, 'living');
      expect(find.text('Помянуть и перейти к усопшим'), findsOneWidget);
      expect(find.text('Помянуть и закончить'), findsNothing);
      await t.tap(find.text('Помянуть и перейти к усопшим'));
      await t.pumpAndSettle();
      expect(r.finished, 0);
      expect(r.advances, 1);
      expect(r.mode, 'batch');
      expectOnlyPart(t, 'departed');
      expect(find.text('Дополнительное поминовение'), findsNothing);
      expect(find.text('Закончить поминовение'), findsNothing);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(find.text('Продолжить поминовение'), findsOneWidget);
      await t.tap(find.text('Продолжить поминовение'));
      await t.pumpAndSettle();
      expectOnlyPart(t, 'departed');
      expect(find.text('Помянуть и закончить'), findsOneWidget);
      expect(find.text('Закончить поминовение'), findsOneWidget);
      await t.tap(find.text('Помянуть и закончить'));
      await t.pumpAndSettle();
      expect(r.partsMarked, 4);
      expect(r.finished, 1);
      expect(r.taken, 2);
      expect(find.text('Службы пока не созданы.'), findsOneWidget);
    },
  );
  testWidgets(
    'departed mandatory batch stays locked with held extras and after restart',
    (t) async {
      final r = PhasesRepository()
        ..status = 'reading'
        ..phase = 'departed'
        ..free = []
        ..cards = [
          PhasesRepository.card('mixed', 'living', readAt: DateTime.now()),
          PhasesRepository.card('mixed', 'departed'),
          PhasesRepository.card('second', 'departed'),
          PhasesRepository.card('held', 'living', readAt: DateTime.now()),
          PhasesRepository.card('held', 'departed'),
        ];
      r.extraParents.add('held');
      await cabinet(t, r);
      for (var i = 0; i < 2; i++) {
        expect(find.text('Закончить поминовение'), findsNothing);
        expect(find.text('Помянуть и закончить'), findsNothing);
        expect(find.text('Продолжить поминовение'), findsNothing);
        expect(find.text('Помянуть'), findsOneWidget);
        await t.pumpWidget(const SizedBox.shrink());
        await cabinet(t, r);
        expect(find.text('Закончить поминовение'), findsNothing);
        await t.tap(find.text('Помянуть'));
        await t.pumpAndSettle();
      }
      expect(find.text('Закончить поминовение'), findsOneWidget);
      expect(find.text('Продолжить поминовение'), findsOneWidget);
      await t.tap(find.text('Продолжить поминовение'));
      await t.pumpAndSettle();
      expect(find.text('Помянуть и закончить'), findsOneWidget);
      expect(find.text('Закончить поминовение'), findsOneWidget);
      expect(r.finished, 0);
    },
  );
  testWidgets(
    'remaining mandatory notes take priority over a restored extra mode',
    (t) async {
      final r = PhasesRepository()
        ..status = 'reading'
        ..phase = 'departed'
        ..mode = 'extra'
        ..free = []
        ..cards = [
          PhasesRepository.card('held', 'departed'),
          PhasesRepository.card('mandatory', 'departed'),
        ];
      r.extraParents.add('held');
      await cabinet(t, r);
      expect(find.text('Помянуть'), findsOneWidget);
      expect(find.text('Закончить поминовение'), findsNothing);
      expect(find.text('Помянуть и закончить'), findsNothing);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(r.cards.firstWhere((n) => n.id == 'mandatory').unread, false);
      expect(r.cards.firstWhere((n) => n.id == 'held').unread, true);
      expect(find.text('Помянуть и закончить'), findsOneWidget);
    },
  );
  testWidgets(
    'no-extra living completion advances without finishing and survives a lost response',
    (t) async {
      final r = PhasesRepository()
        ..free = []
        ..loseAdvanceResponse = true;
      await cabinet(t, r);
      await t.tap(find.text('Начать поминовение'));
      await t.pumpAndSettle();
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      await t.tap(find.text('Перейти к усопшим'));
      await t.pumpAndSettle();
      expect(r.phase, 'departed');
      expect(r.finished, 0);
      r.loseAdvanceResponse = false;
      expectOnlyPart(t, 'departed');
      expect(r.advances, 1);
      await t.pumpWidget(const SizedBox.shrink());
      await cabinet(t, r);
      expectOnlyPart(t, 'departed');
      expect(r.started, 1);
      expect(find.text('Закончить поминовение'), findsNothing);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(find.text('Продолжить поминовение'), findsNothing);
      expect(find.text('Закончить поминовение'), findsOneWidget);
    },
  );
  testWidgets('failed part mark keeps current phase and names', (t) async {
    final r = PhasesRepository()..failMark = true;
    await cabinet(t, r);
    await t.tap(find.text('Начать поминовение'));
    await t.pumpAndSettle();
    await t.tap(find.text('Помянуть'));
    await t.pumpAndSettle();
    expectOnlyPart(t, 'living');
    expect(r.partsMarked, 0);
    expect(r.advances, 0);
  });
  testWidgets('resume extra mode restores only the current part', (t) async {
    final r = PhasesRepository()
      ..status = 'reading'
      ..phase = 'departed'
      ..mode = 'extra'
      ..free = [];
    r.cards = [
      PhasesRepository.card('extra', 'living', readAt: DateTime.now()),
      PhasesRepository.card('extra', 'departed'),
    ];
    r.extraParents.add('extra');
    await cabinet(t, r);
    expectOnlyPart(t, 'departed');
    expect(find.text('Помянуть и закончить'), findsOneWidget);
    expect(find.text('Помянуть и перейти к усопшим'), findsNothing);
  });
  testWidgets('single-phase services finish their applicable phase', (t) async {
    for (final kind in ['moleben', 'panihida']) {
      await t.pumpWidget(const SizedBox.shrink());
      final part = kind == 'moleben' ? 'living' : 'departed';
      final r = PhasesRepository()
        ..kind = kind
        ..free = []
        ..cards = [PhasesRepository.card('one', part)];
      await cabinet(t, r);
      await t.tap(find.text('Начать поминовение'));
      await t.pumpAndSettle();
      expectOnlyPart(t, part);
      expect(find.text('Закончить поминовение'), findsNothing);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(find.text('Перейти к усопшим'), findsNothing);
      await t.tap(find.text('Закончить поминовение'));
      await t.pumpAndSettle();
      expect(r.finished, 1);
    }
  });
  testWidgets(
    'expired living names can be left unconfirmed without trapping the first stage',
    (t) async {
      final r = PhasesRepository()
        ..status = 'reading'
        ..free = []
        ..cards = [
          Zapiska(
            id: 'gone',
            kind: 'proskomidia',
            part: 'living',
            namesCount: 1,
            sweptAt: DateTime.now(),
          ),
          PhasesRepository.card('mixed', 'departed'),
        ];
      await cabinet(t, r);
      expect(find.textContaining('не подтверждено'), findsOneWidget);
      expect(find.byType(NoteSheetView), findsNothing);
      await t.tap(find.text('Перейти к усопшим'));
      await t.pumpAndSettle();
      expectOnlyPart(t, 'departed');
      expect(r.partsMarked, 0);
    },
  );
  testWidgets(
    'sender sees partial completion without a promised date for the unread part',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteSubmissionStatus(
              note: Zapiska(
                id: 'mixed',
                kind: 'proskomidia',
                queueStatus: 'partially-read',
                partStatuses: [
                  NotePartStatus(
                    part: 'living',
                    queueStatus: 'read',
                    readAt: DateTime.now(),
                  ),
                  const NotePartStatus(
                    part: 'departed',
                    queueStatus: 'waiting',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Записка помянута частично'), findsOneWidget);
      expect(find.textContaining('О здравии · помянуто'), findsOneWidget);
      expect(
        find.textContaining('Об упокоении · в очереди, дата пока не назначена'),
        findsOneWidget,
      );
      expect(find.text('Записка помянута'), findsNothing);
    },
  );
}
