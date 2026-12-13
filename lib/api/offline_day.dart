import 'dart:convert';

import 'package:http/http.dart' as http;

import '../dto/bible.dart';
import '../dto/calendar.dart';
import '../dto/text.dart';
import '../store/offline_downloads.dart';
import '../store/bible_bookmark.dart';
import '../utils/bible_editions.dart';
import 'bible.dart';
import 'calendar.dart';
import 'ordo_selection.dart';
import 'reading.dart';

const _reportBucket = 'day_reading_reports';

typedef OfflineBibleLoader =
    Future<http.Response> Function(
      String book,
      int chapter, {
      List<String> editions,
    });

Future<OfflineReport?> getDayOfflineReport(String date) async {
  final report = await offlineStore.readJson(_reportBucket, date);
  return report == null ? null : OfflineReport.fromJson(report);
}

Future<OfflineReport?> getDayAndOrdoReport(String date) async {
  final reports = await Future.wait([
    getDayOfflineReport(date),
    getOrdoDayReport(date),
  ]);
  if (reports.every((report) => report == null)) return null;
  return OfflineReport((reports[0]?.saved ?? 0) + (reports[1]?.saved ?? 0), [
    ...(reports[0]?.missing ?? ['Чтения дня']),
    ...(reports[1]?.missing ?? ['Последование']),
  ]);
}

final _combined = <String, Future<OfflineReport>>{};

Future<OfflineReport> downloadDayAndOrdo(
  String date, {
  List<String> editions = const [],
}) => _combined.putIfAbsent(date, () async {
  try {
    final reports = await Future.wait([
      downloadDayReadings(date, editions: editions),
      downloadOrdo(date),
    ]);
    return OfflineReport(
      reports.fold(0, (total, report) => total + report.saved),
      reports.expand((report) => report.missing).toList(),
    );
  } finally {
    _combined.remove(date);
  }
});

Future<OfflineReport> downloadDayReadings(
  String date, {
  List<String> editions = const [],
  OfflineStore storage = offlineStore,
  Future<http.Response> Function(String) loadDay = fetchCalendarDay,
  Future<http.Response> Function(String) loadText = fetchText,
  OfflineBibleLoader loadChapter = fetchBibleChapter,
  Future<http.Response> Function() loadEditions = fetchBibleEditions,
}) async {
  final previous = await storage.readJson(offlineCalendarBucket, date);
  final missing = <String>[];
  var saved = 0;
  try {
    final raw = previous ?? _json(await loadDay(date));
    if (raw['date'] != null && raw['date'] != date)
      throw const FormatException('Другой день');
    final day = CalendarDay.fromJson(raw);
    await storage.writeJson(offlineCalendarBucket, date, raw);
    saved++;
    final jobs = <(String, Future<void> Function())>[];
    for (final id in day.textIds) {
      jobs.add((
        'Чтение $id',
        () async {
          if (await storage.readJson(offlineReadingBucket, id) != null) return;
          final data = _json(await loadText(id));
          final parsed = Reading.fromJson(data, null);
          if (parsed.content.trim().isEmpty ||
              (parsed.id != id && data['alias'] != id)) {
            throw const FormatException('Тело чтения недоступно');
          }
          await storage.writeJson(offlineReadingBucket, id, data);
        },
      ));
    }

    final chapters = <(String, int)>{};
    final bookmark = await getBibleBookmark().catchError((Object _) => null);
    for (final section in day.readings) {
      for (final item in section.items) {
        for (final passage
            in item.pericope?.targets ?? const <PericopePassage>[]) {
          for (final range in passage.ranges) {
            for (
              var n = range.chapterFrom;
              n > 0 && n <= range.chapterTo && n <= 200;
              n++
            ) {
              chapters.add((passage.bookSlug, n));
            }
          }
        }
        final continuous = item.details.continuous;
        if (continuous != null) {
          chapters.add((continuous.bookSlug, continuous.fromChapter ?? 1));
          if (continuous.fromChapter == null &&
              bookmark?.canonId == continuous.bookSlug) {
            chapters.add((continuous.bookSlug, bookmark!.chapter));
          }
        }
      }
    }
    var codes = canonicalEditionCodes(editions);
    if (chapters.isNotEmpty) {
      try {
        final metadata =
            await storage.readJson(offlineBibleMetadataBucket, 'editions') ??
            _json(await loadEditions());
        codes = canonicalEditionCodes(
          resolveEditionCodes(editions, BibleEditionList.fromJson(metadata)),
        );
        await storage.writeJson(
          offlineBibleMetadataBucket,
          'editions',
          metadata,
        );
      } catch (_) {
        // The chapter endpoint also accepts an explicit set, or all public editions.
      }
    }
    for (final (book, chapter) in chapters) {
      jobs.add((
        'Библия · $book $chapter',
        () async {
          final key = bibleChapterCacheKey(book, chapter, codes);
          var data = await storage.readJson(offlineBibleBucket, key);
          if (data == null) {
            data = _json(await loadChapter(book, chapter, editions: codes));
            if (BibleChapter.fromJson(data).rows.isEmpty)
              throw const FormatException('Нет стихов');
            await storage.writeJson(offlineBibleBucket, key, data);
          }
          await storage.writeJson(offlineBibleBucket, '$book/$chapter', data);
        },
      ));
    }
    for (var index = 0; index < jobs.length; index += 3) {
      await Future.wait(
        jobs.skip(index).take(3).map((job) async {
          final (label, run) = job;
          try {
            await run();
            saved++;
          } catch (_) {
            missing.add(label);
          }
        }),
      );
    }

    final readings = (raw['day'] as Map?)?['readings'];
    if (readings is List) {
      for (final section in readings.whereType<Map>()) {
        for (final item
            in (section['items'] as List? ?? const []).whereType<Map>()) {
          final brief = item['text'];
          final id = brief is Map ? brief['id'] ?? brief['_id'] : null;
          if (id is! String || id.isEmpty) continue;
          final full = await storage.readJson(offlineReadingBucket, id);
          if (full != null) item['text'] = {...brief as Map, ...full};
        }
      }
      await storage.writeJson(offlineCalendarBucket, date, raw);
    }
  } catch (_) {
    missing.add('Календарь чтений');
  }
  final report = OfflineReport(saved, missing);
  await storage.writeJson(_reportBucket, date, report.toJson());
  return report;
}

Map<String, dynamic> _json(http.Response response) {
  if (response.statusCode != 200)
    throw StateError('HTTP ${response.statusCode}');
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}
