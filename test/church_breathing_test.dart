import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/utils/church_breathing.dart';

void main() {
  test('initial vowels receive breathing, preserving accents and spelling', () {
    const examples = {
      'Анны': 'А҆нны',
      'іоа́нна': 'і҆оа́нна',
      'ѻ́льги': 'ѻ҆́льги',
      'ᲂусти́ны': 'ᲂу҆сти́ны',
      'Оусти́ны': 'Оу҆сти́ны',
      'Марі́и-Анны': 'Марі́и-А҆нны',
      'а҆нны': 'а҆нны',
      'а\u0313нны': 'а\u0313нны',
      'Никола́ѧ': 'Никола́ѧ',
      '': '',
      'Екатери́ны': 'Є҆катери́ны',
      'ніки́ты': 'нїки́ты',
      'мела́ніи': 'мела́нїи',
      'діонѵ́сіи': 'дїонѵ́сїи',
      'Аѵгꙋсти́ны': 'А҆ѵгꙋсти́ны',
      'ѷпа́тіа': 'ѵ҆па́тїа',
      'ПА́ѶЛА': 'ПА́ѴЛА',
      'па́ѵла': 'па́ѵла',
      'па́ѷла': 'па́ѵла',
      'па́ѷла': 'па́ѵла',
      'єѷдокі́и': 'є҆ѵдокі́и',
      'саѵла': 'саѵла',
      'мѵро́на': 'мѷро́на',
      'мѷро́на': 'мѷро́на',
      'полѵе́ѵкта': 'полѷе́ѵкта',
      'лѵ́діи': 'лѵ́дїи',
      'паѵ́сїа': 'паѵ́сїа',
      'і҆ѡа́нны': 'і҆ѡа́нны',
    };
    for (final entry in examples.entries) {
      expect(withInitialBreathing(entry.key), entry.value);
      expect(withInitialBreathing(entry.value), entry.value);
    }
  });
}
