/// Adds a missing breathing to initial vowels in Church Slavonic names.
/// Keeps accents and existing Cyrillic/Greek breathing marks unchanged.
String withInitialBreathing(String text) => _normalizeIzhitsa(
  text
      .replaceAll('ѷ', 'ѵ\u030f')
      .replaceAll('Ѷ', 'Ѵ\u030f')
      .replaceAllMapped(_initialVowel, (match) {
        final marks = match[3]!;
        final breathing =
            RegExp('[\u0485\u0486\u0313\u0314\u0343]').hasMatch(marks)
            ? ''
            : '\u0486';
        final vowel = match[2] == 'е'
            ? 'є'
            : match[2] == 'Е'
            ? 'Є'
            : match[2]!;
        return '${match[1]}$vowel$breathing$marks';
      })
      .replaceAllMapped(RegExp(r'[іІїЇ]([\u0300-\u036f\u0483-\u0489]*)'), (
        match,
      ) {
        final letter = match[0]![0];
        final marks = match[1]!;
        final upper = letter == 'І' || letter == 'Ї';
        return marks.isEmpty
            ? (upper ? 'Ї' : 'ї')
            : '${upper ? 'І' : 'і'}$marks';
      }),
);

final _initialVowel = RegExp(
  r'(^|[\s\-–—(«])((?:ᲂу|Оу|оу)|[аеёиоуыэюяіѵїєѣꙗѧѫѹꙋѡѻѽ])([\u0300-\u036f\u0483-\u0489]*)',
  caseSensitive: false,
);

String _normalizeIzhitsa(String text) {
  final expanded = text.replaceAll('ѷ', 'ѵ\u030f').replaceAll('Ѷ', 'Ѵ\u030f');
  return expanded.replaceAllMapped(
    RegExp(r'[ѵѴ]([\u0300-\u036f\u0483-\u0489]*)'),
    (match) {
      final before = expanded
          .substring(0, match.start)
          .replaceFirst(RegExp(r'[\u0300-\u036f\u0483-\u0489]+$'), '');
      final previous = before.isEmpty
          ? ''
          : before[before.length - 1].toLowerCase();
      final marks = match[1]!;
      final vocalic = RegExp(
        r'[\u0300\u0301\u0311\u0313\u0314\u0342\u0343\u0485\u0486]',
      ).hasMatch(marks);
      final consonant = ['а', 'е', 'є'].contains(previous) && !vocalic;
      final cleaned = marks.replaceAll(RegExp(r'[\u0308\u030f]'), '');
      return '${match[0]![0]}$cleaned${!consonant && !vocalic ? '\u030f' : ''}';
    },
  );
}
