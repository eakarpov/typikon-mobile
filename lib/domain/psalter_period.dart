/// Календарные дни считаются в UTC, чтобы переход на летнее время не сдвигал кафизму.
DateTime psalterDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class PsalterPeriod {
  final DateTime start, end;
  final int firstKathisma;
  final bool withPrayers;
  final int? reminderMinutes;
  final Set<String> completed;
  PsalterPeriod({
    required DateTime start,
    required DateTime end,
    this.firstKathisma = 1,
    this.withPrayers = true,
    this.reminderMinutes,
    Set<String> completed = const {},
  }) : start = psalterDate(start),
       end = psalterDate(end),
       completed = Set.unmodifiable(completed) {
    if (days <= 0 || days % 20 != 0)
      throw const FormatException(
        'Период должен содержать целое число кругов по 20 дней. Даты включаются в период.',
      );
    if (firstKathisma < 1 || firstKathisma > 20)
      throw const FormatException('Выберите кафизму от 1 до 20.');
    if (reminderMinutes != null &&
        (reminderMinutes! < 0 || reminderMinutes! >= 1440))
      throw const FormatException('Неверное время напоминания.');
  }
  int get days => end.difference(start).inDays + 1;
  int? indexOn(DateTime date) {
    final index = psalterDate(date).difference(start).inDays;
    return index < 0 || index >= days ? null : index;
  }

  int? kathismaOn(DateTime date) {
    final index = indexOn(date);
    return index == null ? null : (firstKathisma - 1 + index) % 20 + 1;
  }

  bool opensCycle(DateTime date) =>
      indexOn(date) != null && indexOn(date)! % 20 == 0;
  bool closesCycle(DateTime date) =>
      indexOn(date) != null && indexOn(date)! % 20 == 19;
  String dateKey(DateTime date) =>
      psalterDate(date).toIso8601String().substring(0, 10);
  bool isComplete(DateTime date) => completed.contains(dateKey(date));
  PsalterPeriod mark(DateTime date, bool done) => PsalterPeriod(
    start: start,
    end: end,
    firstKathisma: firstKathisma,
    withPrayers: withPrayers,
    reminderMinutes: reminderMinutes,
    completed: {...completed}
      ..removeWhere((key) => key == dateKey(date))
      ..addAll(done ? [dateKey(date)] : []),
  );
  Map<String, dynamic> toJson() => {
    'start': dateKey(start),
    'end': dateKey(end),
    'firstKathisma': firstKathisma,
    'withPrayers': withPrayers,
    'reminderMinutes': reminderMinutes,
    'completed': completed.toList(),
  };
  factory PsalterPeriod.fromJson(Map<String, dynamic> value) => PsalterPeriod(
    start: DateTime.parse(value['start']),
    end: DateTime.parse(value['end']),
    firstKathisma: value['firstKathisma'] as int,
    withPrayers: value['withPrayers'] as bool? ?? true,
    reminderMinutes: value['reminderMinutes'] as int?,
    completed: (value['completed'] as List? ?? []).whereType<String>().toSet(),
  );
}
