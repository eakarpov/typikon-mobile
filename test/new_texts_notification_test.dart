import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:typikon/apiMapper/new_texts.dart';

final baseline = DateTime.utc(2026, 12, 9);
final known = TextNoticeCursor('known', baseline);

http.Response page(Iterable<TextNoticeCursor> items, int total) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'items': [
            for (final item in items)
              {
                'id': item.id,
                'name': 'Текст ${item.id}',
                'updatedAt': item.updatedAt.toIso8601String(),
              },
          ],
          'total': total,
        }),
      ),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class Feed {
  final List<TextNoticeCursor> items;
  final requests = <({DateTime? since, String? id, int offset})>[];

  Feed(this.items);

  Future<http.Response> fetch({
    DateTime? since,
    String? id,
    int offset = 0,
  }) async {
    requests.add((since: since, id: id, offset: offset));
    final matching =
        items
            .where(
              (item) =>
                  (since == null || !item.updatedAt.isBefore(since)) &&
                  (id == null || item.id == id),
            )
            .toList()
          ..sort((a, b) => b.compareTo(a));
    return page(matching.skip(offset).take(1), matching.length);
  }
}

void main() {
  test('сохраняет ID и точное время между проверками', () {
    final restored = TextNoticeCursor.parse(known.encode());
    expect(restored?.compareTo(known), 0);
    expect(TextNoticeCursor.parse('broken'), isNull);
  });

  for (final count in [1, 2, 3, 19, 450]) {
    test(
      'берёт число $count из total, название только для одного текста',
      () async {
        final feed = Feed([
          for (var i = 0; i < count; i++)
            TextNoticeCursor(
              'new-$i',
              baseline.add(Duration(seconds: count - i)),
            ),
          known,
          TextNoticeCursor('older', baseline.subtract(const Duration(days: 1))),
        ]);
        final result = await getNewTexts(known, fetch: feed.fetch);
        expect(result?.count, count);
        expect(result?.checkpoint.id, 'new-0');
        expect(result?.title, count == 1 ? 'Текст new-0' : null);
        expect(feed.requests.length, 3);
        expect(feed.requests.every((request) => request.offset == 0), isTrue);
      },
    );
  }

  test('если новых текстов нет, достаточно одного запроса', () async {
    final feed = Feed([known]);
    expect(await getNewTexts(known, fetch: feed.fetch), isNull);
    expect(feed.requests.single.since, baseline);
  });

  test('отделяет новые записи с той же меткой времени по ID', () async {
    final cursor = TextNoticeCursor('m', baseline);
    final feed = Feed([
      TextNoticeCursor('y', baseline),
      TextNoticeCursor('z', baseline),
      TextNoticeCursor('k', baseline),
      TextNoticeCursor('a', baseline),
      cursor,
    ]);
    final result = await getNewTexts(cursor, fetch: feed.fetch);
    expect(result?.count, 2);
    expect(result?.checkpoint.id, 'z');
  });

  test(
    'удаление прежнего текста не теряет счётчик с сохранённой датой',
    () async {
      final feed = Feed([
        TextNoticeCursor('new', baseline.add(const Duration(seconds: 1))),
        TextNoticeCursor('same-time', baseline),
      ]);
      final result = await getNewTexts(known, fetch: feed.fetch);
      expect(result?.count, 2);
      expect(result?.title, isNull);
    },
  );

  test('переносит прежнюю отметку только с ID и сохраняет число', () async {
    final feed = Feed([
      known,
      TextNoticeCursor('new', baseline.add(const Duration(seconds: 1))),
    ]);
    final result = await getNewTexts(
      null,
      legacyId: known.id,
      fetch: feed.fetch,
    );
    expect(feed.requests.first.id, known.id);
    expect(result?.count, 1);
    expect(result?.title, 'Текст new');
  });

  test('сбой подсчёта не возвращает частичный результат', () async {
    final feed = Feed([
      known,
      TextNoticeCursor('new', baseline.add(const Duration(seconds: 1))),
    ]);
    await expectLater(
      getNewTexts(
        known,
        fetch: ({DateTime? since, String? id, int offset = 0}) async {
          if (since?.isAfter(baseline) == true) return http.Response('', 503);
          return feed.fetch(since: since, id: id, offset: offset);
        },
      ),
      throwsException,
    );
  });
}
