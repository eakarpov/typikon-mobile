import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typikon/components/personal_reminder_timing.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/store/pomyannik_cache.dart';
import 'package:typikon/utils/pomyannik_reminders.dart';

void main() {
  final now = DateTime(2026, 12, 31, 18);
  final mirror = PomyannikMirror(
    userId: 'u',
    fetchedAt: now,
    from: '2026-12-31',
    days: 60,
    events: const [
      UpcomingEvent(
        date: '2027-01-01',
        kind: 'birthday',
        personId: 'p',
        title: 'День рождения: Анна',
      ),
      UpcomingEvent(
        date: '2027-01-01',
        kind: 'nameday',
        personId: 'q',
        title: 'Именины: Мария',
      ),
      UpcomingEvent(
        date: '2027-01-01',
        kind: 'fortieth',
        personId: 'r',
        title: 'Сороковой день: Николай',
      ),
    ],
  );
  ReminderVerdict evening({
    DateTime? at,
    String? last,
    bool names = false,
    Set<String> ids = const {'p', 'q'},
  }) => personalEveVerdict(
    enabled: true,
    mirror: mirror,
    lastNotifiedDate: last,
    now: at ?? now,
    withNames: names,
    notified: ids,
  );
  test(
    'evening begins at 18, targets tomorrow over New Year, respects selected persons',
    () {
      expect(evening(at: DateTime(2026, 12, 31, 17, 59)).shows, false);
      expect(evening().body, 'Завтра именины и день рождения');
      expect(
        evening(names: true, ids: {'p'}).body,
        'Завтра день рождения: Анна',
      );
      expect(evening(names: true, ids: {'q'}).body, 'Завтра именины: Мария');
      expect(evening(ids: {}).shows, false);
      expect(evening(last: '2026-12-31').shows, false);
      expect(evening(at: DateTime(2026, 12, 31, 21)).shows, false);
    },
  );
  test('evening mode omits personal dates from same-day notification', () {
    final at = DateTime(2027, 1, 1, 8);
    final result = pomyannikVerdict(
      enabled: true,
      mirror: mirror,
      lastNotifiedDate: null,
      now: at,
      withNames: true,
      notified: {'p', 'q'},
      personalOnEve: true,
    );
    expect(result.body, 'Сороковой день: Николай');
    expect(evening().shows, true);
  });
  testWidgets('timing choice defaults to same day and persists', (t) async {
    SharedPreferences.setMockInitialValues({});
    expect(await personalRemindersOnEve(), false);
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: PersonalReminderTiming())),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Накануне в 18:00'));
    await t.pumpAndSettle();
    expect(await personalRemindersOnEve(), true);
    await t.tap(find.text('В сам день'));
    await t.pumpAndSettle();
    expect(await personalRemindersOnEve(), false);
  });
}
