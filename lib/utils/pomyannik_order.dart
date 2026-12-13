import '../dto/pomyannik.dart';

const ungroupedPomyannik = '__ungrouped__';
bool pomyannikGroupMatches(Person person, String group) =>
    group.isEmpty ||
    (group == ungroupedPomyannik
        ? person.groups.isEmpty
        : person.groups.contains(group));
int pomyannikGroupPriority(Person person, List<String> groups) {
  var priority = groups.length;
  for (final id in person.groups) {
    final index = groups.indexOf(id);
    if (index >= 0 && index < priority) priority = index;
  }
  return priority;
}

List<Person> prioritizePomyannik(List<Person> persons, List<String> groups) {
  final positions = {for (var i = 0; i < persons.length; i++) persons[i].id: i};
  return [...persons]..sort((a, b) {
    final group = pomyannikGroupPriority(
      a,
      groups,
    ).compareTo(pomyannikGroupPriority(b, groups));
    return group != 0 ? group : positions[a.id]!.compareTo(positions[b.id]!);
  });
}
