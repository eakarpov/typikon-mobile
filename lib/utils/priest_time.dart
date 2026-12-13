import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _ready = false;
void initPriestTimeZones() {
  if (!_ready) {
    tzdata.initializeTimeZones();
    _ready = true;
  }
}

DateTime priestLocalTime(DateTime date, String zone) {
  initPriestTimeZones();
  return tz.TZDateTime.from(date, tz.getLocation(zone));
}

DateTime priestWallTime(DateTime day, int hour, int minute, String zone) {
  initPriestTimeZones();
  final result = tz.TZDateTime(
    tz.getLocation(zone),
    day.year,
    day.month,
    day.day,
    hour,
    minute,
  );
  if (result.year != day.year ||
      result.month != day.month ||
      result.day != day.day ||
      result.hour != hour ||
      result.minute != minute) {
    throw const FormatException(
      'Это местное время отсутствует из-за перевода часов. Выберите другое.',
    );
  }
  return result.toUtc();
}

String priestDateLabel(DateTime? date, String zone) {
  if (date == null) return 'Дата службы не назначена';
  final d = priestLocalTime(date, zone);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} · ${two(d.hour)}:${two(d.minute)} · $zone';
}
