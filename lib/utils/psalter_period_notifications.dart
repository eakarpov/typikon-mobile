import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../domain/psalter_period.dart';

const psalterPeriodNotificationId = 24620;
const psalterPeriodPayload = 'psalter-period';

/// Ближайшие 40 дней без личных имён. Окно обновляется при запуске,
/// фоновых проверках и изменении периода; за его границами уведомлений нет.
Future<void> schedulePsalterPeriodReminder(
  PsalterPeriod? period, {
  DateTime? now,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  for (var i = 0; i < 40; i++) {
    await plugin.cancel(psalterPeriodNotificationId + i);
  }
  if (period?.reminderMinutes == null) return;
  tzdata.initializeTimeZones();
  final zone = await FlutterTimezone.getLocalTimezone();
  final location = tz.getLocation(zone.identifier);
  final at = tz.TZDateTime.from(now ?? DateTime.now(), location);
  final today = psalterDate(at);
  if (today.isAfter(period!.end)) return;
  final base = today.isBefore(period.start) ? period.start : today;
  var next = tz.TZDateTime(
    location,
    base.year,
    base.month,
    base.day,
    period.reminderMinutes! ~/ 60,
    period.reminderMinutes! % 60,
  );
  for (var slot = 0; slot < 40 && !psalterDate(next).isAfter(period.end);) {
    if (next.isAfter(at) && !period.isComplete(next)) {
      await plugin.zonedSchedule(
        psalterPeriodNotificationId + slot,
        'Чтение Псалтири',
        'Сегодня ${period.kathismaOn(next)}-я кафизма. Откройте чтение за период.',
        next,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'psalter_period',
            'Чтение Псалтири за период',
            channelDescription: 'Напоминание о кафизме дня',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: psalterPeriodPayload,
      );
      slot++;
    }
    next = tz.TZDateTime(
      location,
      next.year,
      next.month,
      next.day + 1,
      next.hour,
      next.minute,
    );
  }
}
