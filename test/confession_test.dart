import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/pages/confession_page.dart';
import 'package:typikon/store/confession.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'прочитанная заметка исчезает из хранилища и не восстанавливается от правки',
    () async {
      const disk = FlutterSecureStorage();
      final store = ConfessionStore(persist: () async {});
      final item = store.newDraft().withText('Первый текст');
      final other = store.newDraft().withText('Оставшаяся заметка');
      await disk.write(key: 'session_cookie', value: 'other data');
      await store.saveNote(item, isNew: true);
      await store.saveNote(other, isNew: true);
      await store.saveNote(item.withText('Уточнение'), isNew: false);
      await store.markRead(item.id);
      await store.markRead(item.id);

      final reopened = ConfessionStore(persist: () async {});
      expect((await reopened.load()).notes.single.text, other.text);
      expect((await reopened.history()).enabled, isFalse);
      await expectLater(
        reopened.saveNote(item.withText('Запоздалая правка'), isNew: false),
        throwsStateError,
      );
      expect(await disk.readAll(), {
        'session_cookie': 'other data',
        'note:${other.id}': isNotEmpty,
      });
    },
  );

  test(
    'история создаётся только явным действием и хранит уникальные даты',
    () async {
      var now = DateTime(2026, 12, 9);
      final store = ConfessionStore(now: () => now, persist: () async {});
      expect(await store.finishConfession(), isFalse);
      expect((await store.history()).dates, isEmpty);

      await store.setHistoryEnabled(true);
      final note = store.newDraft().withText('Заметка');
      await store.saveNote(note, isNew: true);
      await store.markRead(note.id);
      expect((await store.history()).dates, isEmpty);
      await store.finishConfession();
      await store.finishConfession();
      expect((await store.history()).dates, ['2026-12-09']);
      now = DateTime(2026, 12, 12);
      final other = store.newDraft().withText('Заметка остаётся в списке');
      await store.saveNote(other, isNew: true);
      await store.finishConfession();
      expect((await store.history()).dates, ['2026-12-12', '2026-12-09']);
      expect((await store.load()).notes.single.id, other.id);

      await store.setHistoryEnabled(false);
      expect(await const FlutterSecureStorage().read(key: 'history'), isNull);
      expect((await store.setHistoryEnabled(true)).dates, isEmpty);
    },
  );

  test(
    'операция ждёт запись на диск, а запоздалая правка ждёт удаления',
    () async {
      final persisted = Completer<void>();
      final waiting = Completer<void>();
      var block = false;
      final store = ConfessionStore(
        persist: () {
          if (!block) return Future<void>.value();
          waiting.complete();
          return persisted.future;
        },
      );
      final note = store.newDraft().withText('Пример');
      await store.saveNote(note, isNew: true);
      block = true;
      var deleted = false;
      final removal = store.markRead(note.id).then((_) => deleted = true);
      await waiting.future;
      expect(deleted, isFalse);
      final lateEdit = expectLater(
        store.saveNote(note, isNew: false),
        throwsStateError,
      );
      persisted.complete();
      await removal;
      await lateEdit;
      expect(deleted, isTrue);
    },
  );

  testWidgets('создание, подтверждение удаления, ошибка и повтор', (
    tester,
  ) async {
    var reject = false;
    final store = ConfessionStore(
      persist: () async {
        if (reject) throw StateError('Storage failed');
      },
    );
    await tester.pumpWidget(MaterialApp(home: ConfessionPage(store: store)));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('хранятся только на этом устройстве'),
      findsOneWidget,
    );
    expect(find.text('Завершить исповедь'), findsNothing);

    Future<void> tapText(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tapText('Новая заметка');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Сохранить заметку'),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), 'Локальная заметка');
    await tester.pump();
    await tapText('Сохранить заметку');

    expect(find.text('Исповедь'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Локальная заметка'));
    await tester.pumpAndSettle();
    expect(find.text('Заметка к исповеди'), findsOneWidget);
    await tester.tap(find.byTooltip('Редактировать заметку'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Уточнённая заметка');
    await tester.pump();
    await tapText('Сохранить заметку');
    await tapText('Прочитано');
    await tapText('Отмена');
    expect(find.text('Уточнённая заметка'), findsOneWidget);

    reject = true;
    await tapText('Прочитано');
    await tapText('Прочитано и удалить');
    expect(find.textContaining('Не удалось удалить заметку'), findsOneWidget);
    expect(find.text('Уточнённая заметка'), findsOneWidget);

    reject = false;
    await tapText('Прочитано');
    await tapText('Прочитано и удалить');
    expect(find.text('Заметка удалена'), findsOneWidget);
    expect(find.text('Пока нет заметок'), findsOneWidget);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
  });

  testWidgets('история доступна из настроек, выключение удаляет даты', (
    tester,
  ) async {
    final store = ConfessionStore(
      now: () => DateTime(2026, 12, 9),
      persist: () async {},
    );
    await tester.pumpWidget(MaterialApp(home: ConfessionPage(store: store)));
    await tester.pumpAndSettle();

    Future<void> openSettings() async {
      await tester.tap(find.byTooltip('Настройки исповеди'));
      await tester.pumpAndSettle();
    }

    Future<void> toggle() async {
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
    }

    await openSettings();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await toggle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завершить исповедь'));
    await tester.pumpAndSettle();

    await openSettings();
    expect(find.text('09.12.2026'), findsOneWidget);
    await toggle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('09.12.2026'), findsOneWidget);
    await toggle();
    await tester.tap(find.text('Выключить и удалить даты'));
    await tester.pumpAndSettle();
    expect(find.text('09.12.2026'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });

  testWidgets('режим читает по порядку и сохраняет непрочитанное при выходе', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 10, 9);
    final store = ConfessionStore(now: () => now, persist: () async {});
    await store.setHistoryEnabled(true);
    for (final text in ['Последняя', 'Вторая', 'Первая']) {
      await store.saveNote(store.newDraft().withText(text), isNew: true);
      now = now.add(const Duration(minutes: 1));
    }

    await tester.pumpWidget(MaterialApp(home: ConfessionPage(store: store)));
    await tester.pumpAndSettle();
    Future<void> start() async {
      await tester.tap(find.byTooltip('Режим исповеди'));
      await tester.pumpAndSettle();
    }

    await start();
    expect(find.text('Войти в режим исповеди?'), findsOneWidget);
    await _tap(tester, 'Отмена');
    expect((await store.load()).notes, hasLength(3));

    await start();
    await _tap(tester, 'Продолжить');
    expect(find.text('Заметка 1 из 3'), findsOneWidget);
    expect(find.text('Первая'), findsOneWidget);
    expect(find.text('Вторая'), findsNothing);
    await _tap(tester, 'Продолжить');
    expect(find.text('Заметка 2 из 3'), findsOneWidget);
    expect(find.text('Вторая'), findsOneWidget);
    expect((await store.load()).notes.map((note) => note.text), [
      'Вторая',
      'Последняя',
    ]);

    await _tap(tester, 'Выйти');
    expect(find.text('Вторая'), findsOneWidget);
    expect(find.text('Последняя'), findsOneWidget);
    expect((await store.history()).dates, isEmpty);

    await start();
    await _tap(tester, 'Продолжить');
    await _tap(tester, 'Продолжить');
    expect(find.text('Заметка 2 из 2'), findsOneWidget);
    expect(find.text('Последняя'), findsOneWidget);
    expect(find.text('Продолжить'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect((await store.load()).notes.single.text, 'Последняя');

    await start();
    await _tap(tester, 'Продолжить');
    expect(find.text('Заметка 1 из 1'), findsOneWidget);
    await _tap(tester, 'Завершить');
    expect(find.text('Пока нет заметок'), findsOneWidget);
    expect((await store.load()).notes, isEmpty);
    expect((await store.history()).dates, ['2026-12-10']);
  });

  testWidgets(
    'режим ждёт запись удаления и повторяет сохранение даты без текста',
    (tester) async {
      final deletion = Completer<void>();
      var persistenceCalls = 0;
      var checkLastStep = false;
      final store = ConfessionStore(
        now: () => DateTime(2026, 12, 10),
        persist: () async {
          if (!checkLastStep) return;
          switch (++persistenceCalls) {
            case 1:
              await deletion.future;
            case 2:
              throw StateError('Test persistence failure');
          }
        },
      );
      await store.setHistoryEnabled(true);
      await store.saveNote(store.newDraft().withText('Текст'), isNew: true);
      await tester.pumpWidget(MaterialApp(home: ConfessionPage(store: store)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Режим исповеди'));
      await tester.pumpAndSettle();
      await _tap(tester, 'Продолжить');
      checkLastStep = true;
      await tester.tap(find.text('Завершить'));
      await tester.pump();
      expect(find.text('Текст'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Завершить'),
            )
            .onPressed,
        isNull,
      );
      deletion.complete();
      await tester.pumpAndSettle();
      expect(find.text('Текст'), findsNothing);
      expect(find.textContaining('Не удалось сохранить дату'), findsOneWidget);
      expect((await store.load()).notes, isEmpty);

      await _tap(tester, 'Завершить');
      expect(persistenceCalls, 3);
      expect(find.text('Дата исповеди сохранена'), findsOneWidget);
      expect((await store.history()).dates, ['2026-12-10']);
    },
  );
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}
