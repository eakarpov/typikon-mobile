import 'package:flutter/foundation.dart';

import '../apiMapper/pomyannik.dart';
import '../dto/pomyannik.dart';
import '../store/pomyannik_cache.dart';
import 'pomyannik_labels.dart';

/// НАПОМИНАНИЕ О ПОМИНАЛЬНОМ ДНЕ.
///
/// Единственное, что приложение умеет, а сайт нет: сказать накануне, а не тогда,
/// когда человек зайдёт сам.
///
/// **Показывается по расписанию системы, а не по нашему.** Отложенных
/// уведомлений (`zonedSchedule`) здесь нет нарочно: каждое такое лежит в базе
/// системы до срабатывания, и год «Сороковой день: Николай» оказался бы там,
/// куда наша очистка при выходе не дотянется, — а на iOS пережил бы и
/// переустановку. Для раздела, вся посылка которого в том, что эти имена
/// принадлежат людям, не выбиравшим это приложение, так нельзя.
///
/// Взамен — пробуждение фоновой задачи, которая и без того ходит за новыми
/// текстами. Цена честная и названа в настройках: **напоминание может прийти
/// позже или не прийти вовсе в день, когда система не дала окна.** Обещать иное
/// про сороковой день хуже, чем не напоминать.
///
/// Отсюда и ворота ниже: окно даёт система, а показываем мы.

/// Раньше восьми утра и позже девяти вечера не показываем.
///
/// Вот и весь ответ на «как не разбудить в три ночи»: задача может проснуться
/// когда угодно, а уведомление уйдёт только внутри этого промежутка.
const int firstHour = 8;
const int lastHour = 21;

/// Зеркало старше двух недель к делу не годится: за это время хозяин мог
/// поправить или убрать имя в вебе, и напоминание о том, кого он убрал, хуже
/// молчания.
const Duration mirrorLifetime = Duration(days: 14);

@immutable
class ReminderVerdict {
  /// Что показать. `null` — не показывать ничего.
  final String? body;

  /// Куда вести по нажатию.
  final String? payload;

  /// Почему промолчали — для отладки и для теста, наружу не идёт.
  final String? silence;

  const ReminderVerdict._({this.body, this.payload, this.silence});

  const ReminderVerdict.silent(String why) : this._(silence: why);

  const ReminderVerdict.show(String body, String payload)
    : this._(body: body, payload: payload);

  bool get shows => body != null;
}

/// Показывать ли напоминание сейчас — и какое.
///
/// Чистое решение, без диска и без сети: ворота здесь такие, что ошибка в них
/// либо будит человека ночью, либо повторяет одно и то же четырежды за утро, и
/// проверять их надо отдельно от всего прочего.
ReminderVerdict pomyannikVerdict({
  required bool enabled,
  required PomyannikMirror? mirror,
  required String? lastNotifiedDate,
  required DateTime now,
  required bool withNames,
  required Set<String> notified,
  bool personalOnEve = false,
}) {
  if (!enabled) return const ReminderVerdict.silent("напоминания выключены");
  if (mirror == null) return const ReminderVerdict.silent("зеркала нет");

  if (now.difference(mirror.fetchedAt) > mirrorLifetime) {
    return const ReminderVerdict.silent("зеркало устарело");
  }

  if (now.hour < firstHour || now.hour >= lastHour) {
    return const ReminderVerdict.silent("не время суток");
  }

  final date = today(now);
  if (lastNotifiedDate == date) {
    return const ReminderVerdict.silent("сегодня уже говорили");
  }

  final events = mirror
      .on(date)
      .where(
        (event) =>
            (!personalOnEve || !personalKinds.contains(event.kind)) &&
            speaksOf(event, notified),
      )
      .toList();
  if (events.isEmpty) {
    return const ReminderVerdict.silent("сегодня нечего сказать");
  }

  // Вчерашнее не доигрываем: «вчера был сороковой день» — это напоминание,
  // которое уже не сработало, и поданное поздно оно только обнадёживает зря.

  if (withNames) {
    final named = events.where((event) => event.title.isNotEmpty).toList();
    if (named.isNotEmpty) {
      return ReminderVerdict.show(
        named.length == 1
            ? named.single.title
            : named.map((e) => e.title).join("; "),
        named.length == 1 && named.single.personId != null
            ? "pomyannik:${named.single.personId}"
            : "pomyannik:upcoming",
      );
    }
  }

  return ReminderVerdict.show(namelessBody(events), "pomyannik:upcoming");
}

/// Именины и дни рождения. Прочие дни — поминальные: третий, девятый,
/// сороковой, годовщина, конец сорокоуста и общие дни поминовения.
const Set<String> personalKinds = {"nameday", "birthday"};

/// Говорить ли об этом событии.
///
/// Поминальные дни — всегда: ради них напоминания и включают. Именины и дни
/// рождения — только отмеченных в карточке (см. [notifiedPersons]).
bool speaksOf(UpcomingEvent event, Set<String> notified) {
  if (!personalKinds.contains(event.kind)) return true;
  final id = event.personId;
  return id != null && notified.contains(id);
}

/// Что сказать без имён.
///
/// Поминальный день без имени назван словами «поминальный день», и так было с
/// самого начала. Но именины — не поминальный день, и назвать их так значило
/// бы напугать: человек подумает о смерти того, у кого праздник.
String namelessBody(List<UpcomingEvent> events) {
  final memorial = events.where((e) => !personalKinds.contains(e.kind)).length;
  final namedays = events.where((e) => e.kind == "nameday").length;
  final birthdays = events.where((e) => e.kind == "birthday").length;

  if (namedays == 0 && birthdays == 0) {
    return memorial == 1
        ? "Сегодня поминальный день"
        : "Сегодня поминальных дней: $memorial";
  }

  final parts = <String>[
    if (namedays > 0) "именины",
    if (birthdays > 0) birthdays == 1 ? "день рождения" : "дни рождения",
    if (memorial > 0) memorial == 1 ? "поминальный день" : "поминальные дни",
  ];
  final head = parts.length == 1
      ? parts.single
      : "${parts.sublist(0, parts.length - 1).join(", ")} и ${parts.last}";
  return "Сегодня $head";
}

/// Обновить зеркало.
///
/// Только из работающего приложения, а не из фоновой задачи, и вот почему: за
/// ответом стоит сессия, она живёт час, а продлить её молча можно лишь там, где
/// есть кому показать окно входа. В фоне попытка почти всегда упиралась бы в
/// отказ, а зеркало всё равно обновляется при следующем открытии приложения.
/// Устаревшее старше двух недель к делу не годится и молчит само.
Future<void> refreshPomyannikMirror(String? userId) async {
  if (userId == null || userId.isEmpty) return;

  try {
    final from = today();
    final upcoming = await getUpcoming(from: from, days: mirrorWindowDays);

    await writePomyannikMirror(
      PomyannikMirror(
        userId: userId,
        fetchedAt: DateTime.now(),
        from: upcoming.from.isEmpty ? from : upcoming.from,
        days: upcoming.days,
        events: upcoming.events,
      ),
      withNames: await namesInReminders(),
    );
  } catch (_) {
    // Сессия протухла, сети нет, сервер молчит — зеркало остаётся прежним. Оно
    // состарится само, и до тех пор напоминание вернее старого, чем никакого.
  }
}

/// Ширина окна зеркала. Шире, чем показывает экран: обновляется оно при
/// открытии приложения, а открывают его не каждый день.
const int mirrorWindowDays = 60;

/// Проверить и, если есть что сказать, сказать.
///
/// [show] отдаётся снаружи: сам показ уведомления живёт в `main.dart` рядом с
/// прочими, а сюда ходит только решение. [now] подменяется тестом.
Future<void> checkPomyannikAndNotify({
  required Future<void> Function(String body, String payload) show,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();

  final onEve = await personalRemindersOnEve();
  final verdict = pomyannikVerdict(
    enabled: await remindersEnabled(),
    mirror: await readPomyannikMirror(),
    lastNotifiedDate: await lastPomyannikNotice(),
    now: at,
    withNames: await namesInReminders(),
    notified: await notifiedPersons(),
    personalOnEve: onEve,
  );
  if (verdict.shows) {
    await show(verdict.body!, verdict.payload!);
    await rememberPomyannikNotice(today(at));
  }
  final evening = personalEveVerdict(
    enabled: await remindersEnabled() && onEve,
    mirror: await readPomyannikMirror(),
    lastNotifiedDate: await lastPersonalEveNotice(),
    now: at,
    withNames: await namesInReminders(),
    notified: await notifiedPersons(),
  );
  if (evening.shows) {
    await show(evening.body!, evening.payload!);
    await rememberPersonalEveNotice(today(at));
  }
}

/// Tomorrow is a calendar day, including across daylight-saving transitions.
ReminderVerdict personalEveVerdict({
  required bool enabled,
  required PomyannikMirror? mirror,
  required String? lastNotifiedDate,
  required DateTime now,
  required bool withNames,
  required Set<String> notified,
}) {
  if (!enabled ||
      mirror == null ||
      now.difference(mirror.fetchedAt) > mirrorLifetime ||
      now.hour < 18 ||
      now.hour >= lastHour ||
      lastNotifiedDate == today(now)) {
    return const ReminderVerdict.silent(
      'вечернее напоминание сейчас не требуется',
    );
  }
  final date = today(DateTime(now.year, now.month, now.day + 1));
  final events = mirror
      .on(date)
      .where((e) => personalKinds.contains(e.kind) && speaksOf(e, notified))
      .toList();
  if (events.isEmpty) {
    return const ReminderVerdict.silent('завтра нет отмеченных праздников');
  }
  final named = events.where((e) => e.title.isNotEmpty).toList();
  if (withNames && named.isNotEmpty) {
    return ReminderVerdict.show(
      'Завтра ${named.map((e) => e.title[0].toLowerCase() + e.title.substring(1)).join("; ")}',
      named.length == 1 && named.single.personId != null
          ? 'pomyannik:${named.single.personId}'
          : 'pomyannik:upcoming',
    );
  }
  return ReminderVerdict.show(
    namelessBody(events).replaceFirst('Сегодня', 'Завтра'),
    'pomyannik:upcoming',
  );
}
