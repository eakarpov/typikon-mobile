import 'package:flutter_test/flutter_test.dart';
import 'package:typikon/dto/pomyannik.dart';
import 'package:typikon/dto/prayer_text.dart';
import 'package:typikon/store/psalter_prayers.dart';
import 'package:typikon/utils/pomyannik_labels.dart';

void main() {
  test(
    'legacy temporary mark remains editable and can coexist with a status',
    () {
      final old = Person.fromJson({
        'id': '1',
        'name': 'Иоанн',
        'rank': 'bolyashchiy',
      });
      expect(old.statusRank, isNull);
      expect(old.temporaryRank, 'bolyashchiy');
      final edited = old.copyWith(
        rank: 'ierey',
        mark: old.temporaryRank,
        signature: 'Иванов',
        groups: ['Родные'],
      );
      expect(edited.toInput(), containsPair('rank', 'ierey'));
      expect(edited.toInput(), containsPair('mark', 'bolyashchiy'));
      expect(edited.toInput(), containsPair('groups', ['Родные']));
    },
  );
  test('expired mark does not remove the status or raw mark', () {
    const person = Person(
      id: '1',
      name: 'Николай',
      rank: 'ierey',
      mark: 'bolyashchiy',
      rankUntil: '2000-01-01',
    );
    expect(person.activeRanks, ['ierey']);
    expect(person.toInput()['mark'], 'bolyashchiy');
  });
  test('null server status does not revive legacy rank', () {
    final p = Person.fromJson({
      'id': '1',
      'name': 'Николай',
      'rank': 'bolyashchiy',
      'statusRank': null,
      'mark': null,
    });
    expect(p.temporaryRank, isNull);
  });
  test('partial dates remain literal and have readable labels', () {
    const p = Person(id: '1', name: 'Мария', born: '1950', died: '--03-12');
    expect(p.toInput()['died'], '--03-12');
    expect(humanDate(p.born), '1950 г.');
    expect(humanDate(p.died), '12 марта');
  });
  test('three slavas have independent lists; empty third stays empty', () {
    const data = PsalterNamedPrayers(
      slots: {
        0: PsalterNamedPrayers(living: [NamedPrayer(text: 'живые')]),
        1: PsalterNamedPrayers(departed: [NamedPrayer(text: 'усопшие')]),
        2: PsalterNamedPrayers(),
      },
    );
    expect(data.forSlava(0).living.single.text, 'живые');
    expect(data.forSlava(0).departed, isEmpty);
    expect(data.forSlava(1).departed.single.text, 'усопшие');
    expect(data.forSlava(2).hasPrayers, isFalse);
  });
  test(
    'personal DTO preserves signature, grouping, deadline and church form',
    () {
      final p = Person.fromJson({
        'id': '1',
        'name': 'Юрий',
        'churchName': 'Георгий',
        'signature': 'Петров',
        'groups': ['Близкие'],
        'mark': 'bolyashchiy',
        'rankUntil': '2099-01-01',
        'slavonic': {'genitive': 'геѡ́ргіа', 'source': 'lexicon'},
      });
      final copy = p.copyWith(relation: 'брат');
      expect(copy.signature, 'Петров');
      expect(copy.slavonic, 'геѡ́ргіа');
      expect(copy.toInput()['rankUntil'], '2099-01-01');
    },
  );
  test('группы передаются по ID, подписи групп остаются представлением', () {
    final p = Person.fromJson({
      'id': '1',
      'name': 'Николай',
      'groups': ['aaaaaaaaaaaaaaaaaaaaaaaa'],
      'groupNames': ['Родные, друзья'],
    });
    expect(p.groups, ['aaaaaaaaaaaaaaaaaaaaaaaa']);
    expect(p.groupNames, ['Родные, друзья']);
    expect(p.copyWith(signature: 'Иванов').groupNames, ['Родные, друзья']);
    expect(p.toInput()['groups'], ['aaaaaaaaaaaaaaaaaaaaaaaa']);
    expect(p.toInput().containsKey('groupNames'), isFalse);
  });
}
