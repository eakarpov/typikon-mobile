import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api/reading.dart';
import 'v2/errors.dart';

class TextNoticeCursor implements Comparable<TextNoticeCursor> {
  final String id;
  final DateTime updatedAt;

  const TextNoticeCursor(this.id, this.updatedAt);

  static TextNoticeCursor? parse(String? saved) {
    if (saved == null) return null;
    final separator = saved.indexOf('|');
    if (separator <= 0) return null;
    final date = DateTime.tryParse(saved.substring(separator + 1));
    return date == null
        ? null
        : TextNoticeCursor(saved.substring(0, separator), date);
  }

  String encode() => '$id|${updatedAt.toUtc().toIso8601String()}';

  @override
  int compareTo(TextNoticeCursor other) {
    final byDate = updatedAt.compareTo(other.updatedAt);
    return byDate == 0 ? id.compareTo(other.id) : byDate;
  }
}

typedef _TextNotice = ({TextNoticeCursor checkpoint, int count, String? title});
typedef _TextEntry = ({TextNoticeCursor cursor, String name});

Future<_TextNotice?> getNewTexts(
  TextNoticeCursor? lastSeen, {
  String? legacyId,
  Future<http.Response> Function({DateTime? since, String? id, int offset})
      fetch =
      fetchUpdatedTexts,
}) async {
  Future<({int total, _TextEntry? item})> load({
    DateTime? since,
    String? id,
    int offset = 0,
  }) async {
    final response = await fetch(since: since, id: id, offset: offset);
    if (response.statusCode != 200) {
      throwV2Error(response, 'Не удалось проверить новые тексты');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final total = data['total'] as int;
    final item = (data['items'] as List).firstOrNull;
    if (item == null) {
      if (offset < total)
        throw const FormatException('Нет строки списка текстов');
      return (total: total, item: null);
    }
    final textId = item['id'] as String;
    final date = DateTime.tryParse(item['updatedAt'] as String? ?? '');
    if (date == null && id != null) return (total: total, item: null);
    if (textId.isEmpty || date == null) {
      throw const FormatException('У текста нет отметки обновления');
    }
    return (
      total: total,
      item: (
        cursor: TextNoticeCursor(textId, date),
        name: item['name'] as String? ?? '',
      ),
    );
  }

  final checkpoint =
      lastSeen ??
      (legacyId == null ? null : (await load(id: legacyId)).item?.cursor);
  final head = await load(since: checkpoint?.updatedAt);
  final newest = head.item;
  if (newest == null ||
      (checkpoint != null && newest.cursor.compareTo(checkpoint) <= 0)) {
    return lastSeen == null && checkpoint != null
        ? (checkpoint: checkpoint, count: 0, title: null)
        : null;
  }
  if (checkpoint == null) {
    return (checkpoint: newest.cursor, count: 0, title: null);
  }

  // В обычном случае достаточно серверного total для строго более новых
  // дат. Находим границу по ID только среди записей той же миллисекунды.
  Future<TextNoticeCursor> at(int offset) async {
    final part = await load(since: checkpoint.updatedAt, offset: offset);
    if (part.total != head.total || part.item == null) {
      throw const FormatException('Список текстов изменился во время проверки');
    }
    return part.item!.cursor;
  }

  var strictlyNewer = 0;
  if (newest.cursor.updatedAt.isAfter(checkpoint.updatedAt)) {
    final strict = await load(
      since: checkpoint.updatedAt.add(const Duration(milliseconds: 1)),
    );
    if (strict.total > head.total ||
        strict.item?.cursor.compareTo(newest.cursor) != 0) {
      throw const FormatException('Список текстов изменился во время проверки');
    }
    strictlyNewer = strict.total;
  }
  var count = strictlyNewer;
  final ties = head.total - strictlyNewer;
  if (ties == 1 && strictlyNewer > 0) {
    final old = (await load(id: checkpoint.id)).item?.cursor;
    if (old?.compareTo(checkpoint) != 0 &&
        (await at(strictlyNewer)).compareTo(checkpoint) > 0) {
      count++;
    }
  } else if (ties > 0) {
    var low = strictlyNewer;
    var high = head.total;
    while (low < high) {
      final middle = low + (high - low) ~/ 2;
      final row = middle == 0 ? newest.cursor : await at(middle);
      if (row.compareTo(checkpoint) > 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    count = low;
  }

  return (
    checkpoint: newest.cursor,
    count: count,
    title: count == 1 ? newest.name : null,
  );
}
