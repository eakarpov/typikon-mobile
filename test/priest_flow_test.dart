import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/apiMapper/priest.dart';
import 'package:typikon/components/note_submission_status.dart';
import 'package:typikon/components/note_sheet.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/dto/priest.dart';
import 'package:typikon/pages/priest_access_page.dart';
import 'package:typikon/pages/priest_cabinet_page.dart';
import 'package:typikon/pages/priest_settings_page.dart';
import 'package:typikon/utils/priest_time.dart';

class FakePriestRepository extends PriestRepository {
  PriestProfile currentProfile = const PriestProfile(
    approved: true,
    title: 'Иерей Николай',
  );
  List<Zapiska> notes = [note('first'), note('second')];
  Set<String> extras = {};
  int waiting = 1, marked = 0, taken = 0, saved = 0, claims = 0;
  bool failMark = false, failQueue = false;
  String status = 'scheduled';
  DateTime? readyAt, editableUntil, serviceDate;
  int edited = 0, deleted = 0;
  bool serviceDeleted = false, failDelete = false;
  @override
  Future<void> deleteService(String id) async {
    if (failDelete) throw Exception('Не удалось удалить службу');
    deleted++;
    serviceDeleted = true;
  }

  @override
  Future<void> editService(
    String id,
    String kind,
    DateTime startsAt,
    String timeZone,
  ) async {
    edited++;
    serviceDate = startsAt;
    readyAt = editableUntil = DateTime.now().add(const Duration(minutes: 2));
  }

  int started = 0, finished = 0, queueLoads = 0;
  @override
  Future<void> startService(String id) async {
    status = 'reading';
    started++;
  }

  @override
  Future<void> finishService(String id) async {
    status = 'finished';
    finished++;
  }

  Map<String, dynamic>? claimInput;
  @override
  Future<PriestProfile> profile() async => currentProfile;
  @override
  Future<List<PriestServiceQueue>> queue() async {
    queueLoads++;
    if (failQueue) throw Exception('Сервер временно недоступен');
    if (serviceDeleted) return [];
    return [
      PriestServiceQueue(
        settings: PriestServiceSettings(
          id: 'service',
          status: status,
          readyAt: readyAt,
          editableUntil: editableUntil,
          kind: 'proskomidia',
          enabled: true,
          startsAt:
              serviceDate ??
              DateTime.utc(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
                12,
              ),
          timeZone: 'Europe/Moscow',
          acceptedNames: notes.length,
        ),
        notes: List.of(notes),
        extraIds: Set.of(extras),
        waitingNotes: waiting,
        waitingNames: waiting,
      ),
    ];
  }

  @override
  Future<void> markRead(String noteId) async {
    if (failMark) throw Exception('Не удалось сохранить отметку');
    marked++;
    notes = [
      for (final n in notes)
        n.id == noteId
            ? Zapiska(
                id: n.id,
                kind: n.kind,
                names: n.names,
                namesCount: n.namesCount,
                readAt: DateTime.now(),
              )
            : n,
    ];
  }

  @override
  Future<String?> takeExtra(String serviceId) async {
    taken++;
    if (waiting == 0) return null;
    notes.add(note('extra'));
    extras.add('extra');
    waiting--;
    return 'extra';
  }

  @override
  Future<void> saveSettings(
    List<PriestServiceSettings> services,
    String donationDetails, {
    bool confirmReschedule = false,
  }) async {
    saved++;
  }

  @override
  Future<String?> submitClaim(Map<String, dynamic> claim) async {
    claims++;
    claimInput = claim;
    currentProfile = PriestProfile(
      claim: PriestClaim(
        title: claim['title'],
        dioceseUrl: claim['dioceseUrl'],
        email: claim['email'],
        status: 'pending',
      ),
    );
    return null;
  }

  static Zapiska note(String id) => Zapiska(
    id: id,
    kind: 'proskomidia',
    namesCount: 1,
    names: [
      const NoteName(
        name: 'Анна',
        kind: living,
        slavonic: 'а҆́нны',
        slavonicSource: 'lexicon',
      ),
    ],
  );
}

Future<Vocabulary> vocabulary() async => const Vocabulary();
Future<void> cabinet(WidgetTester t, FakePriestRepository r) async {
  await t.pumpWidget(
    MaterialApp(
      home: PriestCabinetPage(repository: r, vocabularyLoader: vocabulary),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'pull to refresh works on an empty queue and keeps last successful update on failure',
    (t) async {
      final r = FakePriestRepository()..notes = [];
      await cabinet(t, r);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.textContaining('Обновлено:'), findsOneWidget);
      final initialLoads = r.queueLoads;
      r.notes = [FakePriestRepository.note('arrived')];
      await t.drag(find.byType(ListView), const Offset(0, 350));
      await t.pumpAndSettle();
      expect(r.queueLoads, greaterThan(initialLoads));
      expect(find.textContaining('Записка № arrived'), findsOneWidget);
      final stamp = t.widget<Text>(find.textContaining('Обновлено:')).data;
      r.failQueue = true;
      await t.drag(find.byType(ListView), const Offset(0, 350));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Не удалось обновить очередь.'),
        findsOneWidget,
      );
      expect(find.textContaining('Записка № arrived'), findsOneWidget);
      expect(find.text(stamp!), findsOneWidget);
      r.failQueue = false;
      await t.drag(find.byType(ListView), const Offset(0, 350));
      await t.pumpAndSettle();
      expect(find.textContaining('Не удалось обновить очередь.'), findsNothing);
    },
  );
  testWidgets(
    'service can be edited during preparation; after the window edit disappears',
    (t) async {
      final r = FakePriestRepository()
        ..notes = []
        ..serviceDate = DateTime.now().add(const Duration(hours: 1))
        ..readyAt = DateTime.now().add(const Duration(minutes: 2))
        ..editableUntil = DateTime.now().add(const Duration(minutes: 2));
      await cabinet(t, r);
      expect(find.textContaining('Через пару минут начнётся'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Начать поминовение'),
            )
            .onPressed,
        isNull,
      );
      await t.tap(find.text('Редактировать службу'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Сохранить изменения'));
      await t.tap(find.text('Сохранить изменения'));
      await t.pumpAndSettle();
      expect(r.edited, 1);
      expect(find.text('Кабинет иерея'), findsOneWidget);
      r.readyAt = r.editableUntil = DateTime.now().subtract(
        const Duration(seconds: 1),
      );
      await t.drag(find.byType(ListView), const Offset(0, 350));
      await t.pumpAndSettle();
      expect(find.text('Редактировать службу'), findsNothing);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Начать поминовение'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );
  testWidgets(
    'deletion needs confirmation, handles failure, and removes only a draft',
    (t) async {
      final r = FakePriestRepository()
        ..notes = []
        ..serviceDate = DateTime.now().add(const Duration(hours: 1))
        ..readyAt = DateTime.now().add(const Duration(minutes: 2))
        ..editableUntil = DateTime.now().add(const Duration(minutes: 2));
      await cabinet(t, r);
      await t.tap(find.byTooltip('Меню служб'));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить службу'));
      await t.pumpAndSettle();
      expect(find.text('Удалить службу?'), findsOneWidget);
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(r.deleted, 0);
      r.failDelete = true;
      await t.tap(find.byTooltip('Меню служб'));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить службу'));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить'));
      await t.pumpAndSettle();
      expect(r.deleted, 0);
      expect(find.text('Службы пока не созданы.'), findsNothing);
      r.failDelete = false;
      await t.tap(find.byTooltip('Меню служб'));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить службу'));
      await t.pumpAndSettle();
      await t.tap(find.text('Удалить'));
      await t.pumpAndSettle();
      expect(r.deleted, 1);
      expect(find.text('Службы пока не созданы.'), findsOneWidget);
    },
  );
  testWidgets(
    'delete menu is absent after preparation even for an empty service',
    (t) async {
      final r = FakePriestRepository()
        ..notes = []
        ..readyAt = DateTime.now().subtract(const Duration(seconds: 1))
        ..editableUntil = DateTime.now().subtract(const Duration(seconds: 1));
      await cabinet(t, r);
      await t.tap(find.byTooltip('Меню служб'));
      await t.pumpAndSettle();
      expect(find.text('Удалить службу'), findsNothing);
    },
  );
  test('default settings are off and count 30 names independently', () {
    for (final kind in priestServiceLabels.keys) {
      final s = PriestServiceSettings(kind: kind);
      expect(s.enabled, false);
      expect(s.reminderEnabled, false);
      expect(s.namesLimit, 30);
      expect(s.toJson()['startsAt'], null);
    }
  });
  test('service time uses its IANA zone and rejects nonexistent DST time', () {
    expect(
      priestWallTime(DateTime(2026, 11, 18), 8, 0, 'Europe/Moscow'),
      DateTime.utc(2026, 11, 18, 5),
    );
    expect(
      () => priestWallTime(DateTime(2026, 3, 29), 2, 30, 'Europe/Berlin'),
      throwsFormatException,
    );
  });
  testWidgets(
    'pending claim shows actual web workflow and prevents resubmission',
    (t) async {
      final r = FakePriestRepository()
        ..currentProfile = const PriestProfile(
          claim: PriestClaim(
            title: 'Иерей Николай',
            dioceseUrl: 'https://eparhia.example/clergy',
            email: 'n@eparhia.example',
            status: 'letter-sent',
          ),
        );
      await t.pumpWidget(MaterialApp(home: PriestAccessPage(repository: r)));
      await t.pumpAndSettle();
      expect(find.textContaining('Ответьте на него'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('n@eparhia.example'), findsOneWidget);
    },
  );
  testWidgets('claim validates fields and submits to the shared workflow', (
    t,
  ) async {
    final r = FakePriestRepository()..currentProfile = const PriestProfile();
    await t.pumpWidget(MaterialApp(home: PriestAccessPage(repository: r)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Подать заявку'));
    await t.tap(find.text('Подать заявку'));
    await t.pumpAndSettle();
    expect(r.claims, 0);
    await t.enterText(find.byType(TextFormField).at(0), 'Иерей Николай');
    await t.enterText(
      find.byType(TextFormField).at(1),
      'https://eparhia.example/clergy',
    );
    await t.enterText(find.byType(TextFormField).at(2), 'n@eparhia.example');
    await t.ensureVisible(find.text('Подать заявку'));
    await t.tap(find.text('Подать заявку'));
    await t.pumpAndSettle();
    expect(r.claims, 1);
    expect(r.claimInput?['email'], 'n@eparhia.example');
    expect(find.textContaining('Заявка рассматривается'), findsOneWidget);
  });
  testWidgets(
    'opening a list note does not mark it; reading advances and completes',
    (t) async {
      final r = FakePriestRepository();
      await cabinet(t, r);
      await t.tap(find.textContaining('№ first'));
      await t.pumpAndSettle();
      expect(r.marked, 0);
      expect(find.textContaining('А҆́нны'), findsOneWidget);
      Navigator.of(t.element(find.byType(NoteSheetView).first)).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Начать поминовение'));
      await t.pumpAndSettle();
      expect(find.textContaining('Записка 1 из 2'), findsOneWidget);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(r.marked, 1);
      expect(find.textContaining('Записка 2 из 2'), findsOneWidget);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      expect(find.text('Все записки на эту службу помянуты.'), findsOneWidget);
      expect(find.text('Продолжить поминовение'), findsOneWidget);
    },
  );
  testWidgets('failed mark keeps the current note and does not advance', (
    t,
  ) async {
    final r = FakePriestRepository()..failMark = true;
    await cabinet(t, r);
    await t.tap(find.text('Начать поминовение'));
    await t.pumpAndSettle();
    await t.tap(find.text('Помянуть'));
    await t.pumpAndSettle();
    expect(r.marked, 0);
    expect(find.textContaining('Записка 1 из 2'), findsOneWidget);
    expect(find.text('Не удалось сохранить отметку'), findsOneWidget);
  });
  testWidgets(
    'restart resumes unread note; extra mode has explicit stop and remaining count',
    (t) async {
      final r = FakePriestRepository();
      await r.markRead('first');
      r.status = 'reading';
      await cabinet(t, r);
      expect(find.text('Начать поминовение'), findsNothing);
      expect(find.textContaining('Записка 2 из 2'), findsOneWidget);
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
      await t.tap(find.text('Продолжить поминовение'));
      await t.pumpAndSettle();
      expect(r.taken, 1);
      expect(find.text('Помянуть и закончить'), findsOneWidget);
      expect(find.text('Помянуть и далее · ещё 0'), findsOneWidget);
      await t.tap(find.text('Помянуть и закончить'));
      await t.pumpAndSettle();
      expect(r.taken, 1);
      expect(r.marked, 3);
      expect(r.finished, 1);
      expect(find.text('Службы пока не созданы.'), findsOneWidget);
    },
  );
  testWidgets('temporary network error keeps reading and polling recovers', (
    t,
  ) async {
    final r = FakePriestRepository()..status = 'reading';
    await cabinet(t, r);
    r.failQueue = true;
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(find.text('Помянуть'), findsOneWidget);
    expect(
      find.text('Не удалось обновить очередь. Проверьте подключение.'),
      findsOneWidget,
    );
    r.failQueue = false;
    r.status = 'expired';
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(
      find.text('Не удалось обновить очередь. Проверьте подключение.'),
      findsNothing,
    );
    expect(find.text('Службы пока не созданы.'), findsOneWidget);
  });
  testWidgets('active service restores locked reading and hides all filters', (
    t,
  ) async {
    final r = FakePriestRepository()..status = 'reading';
    await cabinet(t, r);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    expect(find.text('Начать поминовение'), findsNothing);
    expect(find.text('Закончить поминовение'), findsNothing);
    expect(t.widget<PopScope>(find.byType(PopScope).first).canPop, false);
    while (find.text('Помянуть').evaluate().isNotEmpty) {
      await t.tap(find.text('Помянуть'));
      await t.pumpAndSettle();
    }
    expect(find.text('Закончить поминовение'), findsOneWidget);
    await t.tap(find.text('Закончить поминовение'));
    await t.pumpAndSettle();
    expect(r.finished, 1);
    expect(t.widget<PopScope>(find.byType(PopScope).first).canPop, true);
    expect(find.text('Службы пока не созданы.'), findsOneWidget);
  });
  testWidgets(
    'priest sees starred unknown names with a short neutral warning',
    (t) async {
      final r = FakePriestRepository()
        ..status = 'reading'
        ..notes = [
          const Zapiska(
            id: 'unknown',
            kind: 'proskomidia',
            namesCount: 1,
            names: [NoteName(name: 'Неизвестное', kind: living)],
          ),
        ];
      await cabinet(t, r);
      expect(find.text('Неизвестное*'), findsOneWidget);
      expect(find.text('* Без склонения'), findsOneWidget);
      expect(find.textContaining('как вы'), findsNothing);
    },
  );
  testWidgets('service creation and archive live in the overflow menu', (
    t,
  ) async {
    final r = FakePriestRepository();
    await cabinet(t, r);
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
    for (final text in ['Создать службу', 'Список служб', 'Архив служб']) {
      expect(find.text(text), findsOneWidget);
    }
    await t.tap(find.text('Создать службу'));
    await t.pumpAndSettle();
    expect(find.text('Тип службы'), findsOneWidget);
    expect(find.text('Выбрать дату и время'), findsOneWidget);
  });
  testWidgets(
    'new settings expose three disabled services and optional donations',
    (t) async {
      final r = FakePriestRepository();
      await t.pumpWidget(
        MaterialApp(
          home: PriestSettingsPage(profile: r.currentProfile, repository: r),
        ),
      );
      await t.pumpAndSettle();
      for (final kind in priestServiceLabels.keys) {
        final f = find.byKey(ValueKey('limit:$kind'));
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        expect(t.widget<TextFormField>(f).initialValue, '30');
      }
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(
        find.text('Реквизиты для пожертвований · необязательно'),
        findsOneWidget,
      );
      expect(r.saved, 0);
    },
  );
  testWidgets(
    'receipt exposes date and recipient details only after assignment',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: NoteSubmissionStatus(
              note: Zapiska(
                id: 'n',
                kind: 'proskomidia',
                queueStatus: 'waiting',
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('ближайшую возможную дату'), findsOneWidget);
      expect(find.text('Поддержать пожертвованием'), findsNothing);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteSubmissionStatus(
              note: Zapiska(
                id: 'n',
                kind: 'proskomidia',
                assignment: NoteAssignment(
                  serviceId: 's',
                  timeZone: 'Europe/Moscow',
                  startsAt: DateTime.utc(2026, 11, 18, 5),
                  title: 'Иерей Николай',
                  donationDetails: 'Тестовые реквизиты',
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('18.11.2026 · 08:00'), findsOneWidget);
      expect(find.text('Поддержать пожертвованием'), findsOneWidget);
    },
  );
  testWidgets('reading remains usable on a narrow phone with enlarged text', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final r = FakePriestRepository();
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: PriestCabinetPage(repository: r, vocabularyLoader: vocabulary),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Начать поминовение'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Помянуть'), findsOneWidget);
    await t.tap(find.text('Помянуть'));
    await t.pumpAndSettle();
    expect(r.marked, 1);
    expect(t.takeException(), isNull);
  });
}
