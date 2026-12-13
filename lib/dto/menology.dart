const defaultMenologyUstav = 'jerusalem/rus-synodal';

enum MenologyStyle {
  gregorian('Григорианский'),
  julian('Юлианский'),
  revised('Новоюлианский');

  const MenologyStyle(this.label);
  final String label;
}

class MenologyUstav {
  const MenologyUstav(this.id, this.label, this.style);

  final String id, label;
  final MenologyStyle style;
}

const synodalMenology = MenologyUstav(
  defaultMenologyUstav,
  'Иерусалимский · Русский синодальный',
  MenologyStyle.julian,
);

typedef MenologyDate = ({int year, int month, int day});
typedef MenologyDay = ({String civil, int number});
typedef MenologyMonth = ({
  int year,
  int month,
  int leading,
  List<MenologyDay> days,
});

const menologyMonths = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];

String _pad(int value) => value.toString().padLeft(2, '0');

String civilMenologyKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${_pad(date.month)}-${_pad(date.day)}';

String formatMenologyDate(MenologyDate date) =>
    '${_pad(date.day)}.${_pad(date.month)}.${date.year.toString().padLeft(4, '0')}';

const _epoch = 2440588;
const _day = Duration(days: 1);

int _jdn(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay +
    _epoch;

int _daysBeforeYear(int year, MenologyStyle style) {
  final y = year - 1;
  return 365 * y +
      y ~/ 4 -
      switch (style) {
        MenologyStyle.julian => 0,
        MenologyStyle.revised => y ~/ 100 - (y + 700) ~/ 900 - (y + 300) ~/ 900,
        MenologyStyle.gregorian => y ~/ 100 - y ~/ 400,
      };
}

int _monthLength(int year, int month, MenologyStyle style) {
  const lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  final leap =
      _daysBeforeYear(year + 1, style) - _daysBeforeYear(year, style) == 366;
  return lengths[month - 1] + (month == 2 && leap ? 1 : 0);
}

int _firstOfYear(int year, MenologyStyle style) {
  final base = _jdn(DateTime.utc(2000));
  if (style == MenologyStyle.julian) {
    return _jdn(DateTime.utc(2000, 1, 14)) +
        _daysBeforeYear(year, style) -
        _daysBeforeYear(2000, style);
  }
  return base + _daysBeforeYear(year, style) - _daysBeforeYear(2000, style);
}

MenologyDate _displayed(int day, MenologyStyle style) {
  var year = (day - _firstOfYear(1, style)) ~/ 366 + 1;
  while (_firstOfYear(year + 1, style) <= day) {
    year++;
  }
  var rest = day - _firstOfYear(year, style);
  var month = 1;
  while (rest >= _monthLength(year, month, style)) {
    rest -= _monthLength(year, month, style);
    month++;
  }
  return (year: year, month: month, day: rest + 1);
}

MenologyDate displayedMenologyDate(DateTime date, MenologyStyle style) =>
    _displayed(_jdn(date), style);

int menologyYearOf(
  DateTime date, {
  required bool churchYear,
  required MenologyStyle churchStyle,
}) {
  if (!churchYear) return date.year;
  final shown = displayedMenologyDate(date, churchStyle);
  return shown.year - (shown.month < 9 ? 1 : 0);
}

List<MenologyMonth> menologyYear({
  required int year,
  required bool churchYear,
  required MenologyStyle style,
  required MenologyStyle churchStyle,
}) {
  int boundary(int year) {
    if (!churchYear) return _jdn(DateTime.utc(year));
    return _firstOfYear(year, churchStyle) +
        [
          for (var month = 1; month < 9; month++)
            _monthLength(year, month, churchStyle),
        ].fold(0, (a, b) => a + b);
  }

  final months = <MenologyMonth>[];
  final end = boundary(year + 1);
  for (var point = boundary(year); point < end; point++) {
    final date = DateTime.utc(1970).add(_day * (point - _epoch));
    final shown = _displayed(point, style);
    if (months.isEmpty ||
        months.last.month != shown.month ||
        months.last.year != shown.year) {
      months.add((
        year: shown.year,
        month: shown.month,
        leading: date.weekday - 1,
        days: [],
      ));
    }
    months.last.days.add((civil: civilMenologyKey(date), number: shown.day));
  }
  return months;
}

class MenologyMark {
  const MenologyMark(this.sign, this.fasting, this.majorFeasts);

  factory MenologyMark.fromJson(Map<String, dynamic> json) {
    final fasting = json['fasting'] as String;
    if (!menologyFasting.containsKey(fasting)) {
      throw const FormatException('Unknown fasting mark');
    }
    final feasts = <String>[];
    for (final item in json['feasts'] as List) {
      final label = item['label'] as String;
      if (item['major'] as bool) feasts.add(label);
    }
    return MenologyMark(json['sign'] as String?, fasting, feasts);
  }

  final String? sign;
  final String fasting;
  final List<String> majorFeasts;
}

const menologyFasting = {
  'fast': 'Постный день',
  'free': 'Поста нет',
  'mixed': 'Разные правила поста',
  'unknown': 'Сведений о посте нет',
};

class MenologyRange {
  const MenologyRange(this.marks, this.complete);

  factory MenologyRange.fromJson(
    Map<String, dynamic> json,
    MenologyMonth month,
  ) {
    final expected = {for (final day in month.days) day.civil};
    final marks = <String, MenologyMark>{};
    for (final row in (json['days'] as List).cast<Map<String, dynamic>>()) {
      if (!expected.remove(row['date'])) {
        throw const FormatException('Unexpected menology date');
      }
      marks[row['date'] as String] = MenologyMark.fromJson(row);
    }
    return MenologyRange(
      marks,
      expected.isEmpty && (json['failed'] as List).isEmpty,
    );
  }

  final Map<String, MenologyMark> marks;
  final bool complete;
}
