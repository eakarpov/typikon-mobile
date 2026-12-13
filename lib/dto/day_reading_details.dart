import 'pericope.dart';

String _text(dynamic value) => value is String ? value : '';

Map<String, List<Pericope>> readingsByMemory(
  Iterable<(ReadingAssignment?, Pericope?)> items,
) {
  final result = <String, List<Pericope>>{};
  for (final (assignment, pericope) in items) {
    if (assignment == null || pericope == null) continue;
    for (final memory in assignment.memories.keys) {
      (result[memory] ??= []).add(pericope);
    }
  }
  return result;
}

Uri? readingSourceUri(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

class ReadingAssignment {
  final String kind, date, title, rule;
  final bool underSameReading;
  final int? sundayGospel;
  final Uri? source;
  final Map<String, String> memories;

  ReadingAssignment.fromJson(Map json)
    : kind = _text(json['kind']),
      date = _text(json['date']),
      title = _text(json['title']),
      rule = _text(json['rule']),
      underSameReading = json['underSameReading'] == true,
      sundayGospel = int.tryParse('${json['sundayGospel']}'),
      source = readingSourceUri(_text(json['sourceUrl'])),
      memories = _memories(json);

  static Map<String, String> _memories(Map json) {
    final result = <String, String>{};
    final primary = _text(json['memoryId']);
    if (primary.isNotEmpty) result[primary] = _text(json['title']);
    final listed = json['memories'];
    if (listed is List) {
      for (final memory in listed.whereType<Map>()) {
        final id = _text(memory['id']);
        if (id.isNotEmpty) result[id] = _text(memory['title']);
      }
    }
    return result;
  }

  String get label {
    final dateParts = date.split('-');
    final displayDate = dateParts.length == 3
        ? dateParts.reversed.join('.')
        : date;
    final kindLabel = switch (kind) {
      'regular' => 'Рядовое',
      'saint' => 'Святому',
      'feast' => title.isEmpty ? 'Праздничное' : 'Празднику',
      'sunday' =>
        sundayGospel == null
            ? 'Воскресное утреннее'
            : 'Воскресное утреннее · $sundayGospel-е из 11',
      'transferred' =>
        date.isEmpty ? 'Перенесённое' : 'Рядовое за $displayDate',
      _ => '',
    };
    return [
      kindLabel,
      title,
      if (underSameReading) 'под зачало',
    ].where((part) => part.isNotEmpty).join(' · ');
  }
}

class ContinuousReading {
  final String bookSlug, label;
  final int? fromChapter;
  final Uri? source;

  ContinuousReading.fromJson(Map json)
    : bookSlug = _text(json['bookSlug']),
      label = _text(json['label']),
      fromChapter = int.tryParse('${json['fromChapter']}'),
      source = readingSourceUri(_text(json['sourceUrl']));

  String get title => label.isEmpty ? 'Сквозное чтение' : label;
}

class DayReadingDetails {
  final ReadingAssignment? assignment;
  final ContinuousReading? continuous;
  final String bookId, bookName, alias;
  final int? statia, bookIndex;
  final bool churchSlavonic;

  const DayReadingDetails({
    this.assignment,
    this.continuous,
    this.bookId = '',
    this.bookName = '',
    this.alias = '',
    this.statia,
    this.bookIndex,
    this.churchSlavonic = false,
  });

  factory DayReadingDetails.fromJson(Map json) {
    final assignment = json['readingAssignment'];
    final continuous = json['continuousReading'];
    final text = json['text'];
    final book = text is Map ? text['book'] : null;
    return DayReadingDetails(
      assignment: assignment is Map
          ? ReadingAssignment.fromJson(assignment)
          : null,
      continuous: continuous is Map && _text(continuous['bookSlug']).isNotEmpty
          ? ContinuousReading.fromJson(continuous)
          : null,
      alias: text is Map ? _text(text['alias']) : '',
      bookId: book is Map
          ? _text(book['id'] ?? book['_id'])
          : _text(text is Map ? text['bookId'] : null),
      bookName: book is Map ? _text(book['name']) : '',
      bookIndex: int.tryParse('${text is Map ? text['bookIndex'] : null}'),
      statia: int.tryParse('${json['statia']}'),
      churchSlavonic: text is Map && text['csSource'] == true,
    );
  }
}
