import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/domain/psalter_period.dart';
import 'package:typikon/utils/psalter_period_notifications.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  const notifications = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  late DateTime start;
  late DateTime end;
  setUp(() {
    // The notifications plugin validates against the wall clock.
    final today = DateTime.now().toUtc();
    start = DateTime.utc(today.year, today.month, today.day + 2);
    end = start.add(const Duration(days: 39));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, (call) async {
          calls.add(call);
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_timezone'),
          (_) async => 'Europe/Moscow',
        );
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  test(
    'планирует 40 конечных уведомлений в местное время; отметка исключает день',
    () async {
      final omitted = start.add(const Duration(days: 3));
      final p = PsalterPeriod(
        start: start,
        end: end,
        firstKathisma: 13,
        reminderMinutes: 1215,
      ).mark(omitted, true);
      await schedulePsalterPeriodReminder(
        p,
        now: start.subtract(const Duration(hours: 4)),
      );
      final scheduled = calls
          .where((c) => c.method == 'zonedSchedule')
          .map((c) => c.arguments as Map)
          .toList();
      expect(scheduled.length, 39);
      expect(scheduled.first['scheduledDateTime'], '${_date(start)}T20:15:00');
      expect(scheduled.last['scheduledDateTime'], '${_date(end)}T20:15:00');
      expect(scheduled.first['timeZoneName'], 'Europe/Moscow');
      expect(scheduled.first['body'], contains('13-я кафизма'));
      expect(scheduled.first['payload'], psalterPeriodPayload);
      expect(
        scheduled.any(
          (c) => (c['scheduledDateTime'] as String).startsWith(_date(omitted)),
        ),
        isFalse,
      );
      expect(
        scheduled.any((c) => c['matchDateTimeComponents'] != null),
        isFalse,
      );
    },
  );
  test(
    'после времени сегодняшнего напоминания начинает с завтра; после периода отменяет',
    () async {
      final p = PsalterPeriod(
        start: start,
        end: end,
        reminderMinutes: 1200,
      );
      await schedulePsalterPeriodReminder(
        p,
        now: end.subtract(const Duration(hours: 6)),
      );
      var scheduled = calls.where((c) => c.method == 'zonedSchedule').toList();
      expect(scheduled.length, 1);
      expect(
        (scheduled.single.arguments as Map)['scheduledDateTime'],
        '${_date(end)}T20:00:00',
      );
      calls.clear();
      await schedulePsalterPeriodReminder(
        p,
        now: end.add(const Duration(days: 1)),
      );
      expect(calls.where((c) => c.method == 'zonedSchedule'), isEmpty);
      expect(calls.where((c) => c.method == 'cancel').length, 40);
    },
  );
}

String _date(DateTime value) => value.toIso8601String().substring(0, 10);
