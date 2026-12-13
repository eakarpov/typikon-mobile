const ageRanks = {'mladenets', 'otrok', 'otrokovitsa'};
bool ageRankSuitsSex(String? rank, String? sex) => rank == 'otrok'
    ? sex == 'm'
    : rank == 'otrokovitsa'
    ? sex == 'f'
    : true;
int? personAge({
  String? born,
  String? died,
  required String kind,
  required String on,
}) {
  final until = kind == 'departed' ? died : on;
  final full = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  if (!full.hasMatch(born ?? '') ||
      !full.hasMatch(until ?? '') ||
      born!.compareTo(until!) > 0)
    return null;
  final birth = DateTime.tryParse(born), at = DateTime.tryParse(until);
  if (birth == null || at == null) return null;
  return at.year -
      birth.year -
      (at.month < birth.month || at.month == birth.month && at.day < birth.day
          ? 1
          : 0);
}

String? effectiveAgeStatus({
  String? rank,
  String? born,
  String? died,
  String? sex,
  required String kind,
  required String on,
}) {
  if (rank != null && !ageRanks.contains(rank)) return rank;
  final age = personAge(born: born, died: died, kind: kind, on: on);
  if (age == null) return ageRankSuitsSex(rank, sex) ? rank : null;
  if (age < 7) return 'mladenets';
  if (age < 14)
    return sex == 'm'
        ? 'otrok'
        : sex == 'f'
        ? 'otrokovitsa'
        : null;
  return null;
}

String? lifeDatesError(String? born, String? died, String kind) {
  if (kind != 'departed') return null;
  final datedYear = RegExp(r'^(\d{4})(?:-\d{2}-\d{2})?$');
  final birth = datedYear.firstMatch(born ?? ''),
      death = datedYear.firstMatch(died ?? '');
  if (birth == null || death == null) return null;
  final earlierYear = int.parse(death[1]!) < int.parse(birth[1]!);
  final earlierDate =
      born!.length == 10 && died!.length == 10 && died.compareTo(born) < 0;
  return earlierYear || earlierDate
      ? 'Дата преставления не может быть раньше даты рождения.'
      : null;
}
