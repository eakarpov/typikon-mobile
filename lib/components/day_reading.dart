import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dto/day_reading_details.dart';
import '../api/constants.dart';
import '../dto/pericope.dart';
import '../fonts/reading_fonts.dart';
import '../store/bible_bookmark.dart';
import '../utils/bible_route.dart';
import '../utils/reading_style.dart';
import '../utils/script_convert.dart';
import '../utils/text.dart';
import 'selection_menu.dart';
import 'verse_list.dart';

class DayReadingInfo extends StatelessWidget {
  final DayReadingDetails details;
  final String description, cite, title, content;
  final Map<String, List<Pericope>> memoryReadings;

  const DayReadingInfo({
    super.key,
    required this.details,
    required this.title,
    this.description = '',
    this.cite = '',
    this.content = '',
    this.memoryReadings = const {},
  });

  @override
  Widget build(BuildContext context) {
    final assignment = details.assignment;
    final source = assignment?.source ?? details.continuous?.source;
    final parts = content.isEmpty ? 0 : getStatias(content).length;
    final statia = details.statia ?? (parts > 1 ? 1 : null);
    final bookLabel = [
      details.bookName,
      if (details.bookIndex != null) '№ ${details.bookIndex}',
      if (statia != null && statia > 0)
        parts > 1 && statia <= parts
            ? 'Статия $statia из $parts'
            : 'Статия $statia',
    ].where((part) => part.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (assignment != null && assignment.label.isNotEmpty)
          Text(assignment.label),
        if (bookLabel.isNotEmpty) Text(bookLabel),
        if (description.isNotEmpty && description != title) Text(description),
        if ((assignment?.memories.isNotEmpty ?? false) || source != null)
          Wrap(
            children: [
              for (final memory
                  in assignment?.memories.entries ??
                      const <MapEntry<String, String>>[])
                TextButton(
                  onPressed: () => _openMemory(context, memory),
                  child: Text(
                    memory.value.isEmpty || memory.value == assignment?.title
                        ? 'Открыть память'
                        : memory.value,
                  ),
                ),
              if (source != null)
                TextButton(
                  onPressed: () =>
                      launchUrl(source, mode: LaunchMode.externalApplication),
                  child: const Text('Источник назначения'),
                ),
            ],
          ),
        if (cite.isNotEmpty && cite != source?.toString())
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Пояснение назначения'),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            expandedAlignment: Alignment.centerLeft,
            children: [Text(cite)],
          ),
      ],
    );
  }

  void _openMemory(BuildContext context, MapEntry<String, String> memory) {
    final readings = memoryReadings[memory.key] ?? const [];
    final source = Uri.parse(
      apiBaseUrl,
    ).replace(pathSegments: ['memories', memory.key], fragment: 'scripture');
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(memory.value.isEmpty ? 'Память' : memory.value),
          ),
          body: ListView(
            children: [
              for (final reading in readings)
                ListTile(
                  title: Text(reading.label),
                  onTap: () => openDayPericope(context, reading),
                ),
              ListTile(
                title: const Text('Карточка памяти →'),
                onTap: () =>
                    launchUrl(source, mode: LaunchMode.externalApplication),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> openContinuousReading(
  BuildContext context,
  ContinuousReading reading,
) async {
  final saved = reading.fromChapter == null ? await getBibleBookmark() : null;
  if (!context.mounted) return;
  final chapter =
      reading.fromChapter ??
      (saved?.canonId == reading.bookSlug ? saved?.chapter : null);
  await Navigator.pushNamed(
    context,
    '/bible',
    arguments: chapter == null
        ? reading.bookSlug
        : bibleRouteArgument(reading.bookSlug, chapter: chapter),
  );
}

class DayReadingBody extends StatelessWidget {
  final DayReadingDetails details;
  final Pericope? pericope;
  final String? textId;
  final String content;

  const DayReadingBody({
    super.key,
    required this.details,
    required this.pericope,
    required this.textId,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    if (pericope case final reading?) return DayPericopeView(pericope: reading);
    if (details.continuous case final reading?) {
      final chapter = reading.fromChapter;
      return TextButton(
        onPressed: () => openContinuousReading(context, reading),
        child: Text(
          chapter == null ? 'Продолжить чтение →' : 'Читать с главы $chapter →',
        ),
      );
    }
    final id = textId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (content.isNotEmpty)
          ReadingText(
            statiaContent(content, details.statia),
            churchSlavonic: details.churchSlavonic,
          )
        else if (id == null || id.isEmpty)
          const ReadingText('Текст пока недоступен.', italic: true),
        if (id != null && id.isNotEmpty)
          TextButton(
            onPressed: () =>
                Navigator.pushNamed(context, '/reading', arguments: id),
            child: const Text('Полный текст →'),
          ),
        if (details.bookId.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pushNamed(
              context,
              '/library',
              arguments: details.bookId,
            ),
            child: const Text('К книге →'),
          ),
      ],
    );
  }
}

void _openPassage(BuildContext context, PericopePassage part) {
  Navigator.pushNamed(
    context,
    '/bible',
    arguments: bibleRouteArgument(
      part.bookSlug,
      chapter: part.ranges.first.chapterFrom,
      ranges: part.ranges,
    ),
  );
}

void openDayPericope(BuildContext context, Pericope pericope) {
  final targets = pericope.targets;
  if (targets.length == 1) {
    _openPassage(context, targets.single);
  } else {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(pericope.label)),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: DayPericopeView(pericope: pericope),
          ),
        ),
      ),
    );
  }
}

class DayPericopeView extends StatelessWidget {
  final Pericope pericope;

  const DayPericopeView({super.key, required this.pericope});

  @override
  Widget build(BuildContext context) {
    final targets = pericope.targets;
    final language = pericope.resolvedLang;
    final script = switch (language) {
      null || '' || 'cs' || 'cu' => TextScript.church,
      'cu_gr' => TextScript.civil,
      _ => TextScript.other,
    };
    final fallback =
        language != null &&
        pericope.requestedLang != null &&
        language != pericope.requestedLang;
    final localeName = switch (language) {
      'cs' || 'cu' || 'cu_gr' => 'церковнославянский',
      'ru' => 'русский',
      'grc' => 'древнегреческий',
      _ => language,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fallback) Text('Язык доступного текста: $localeName'),
        if (pericope.verses.isNotEmpty)
          SelectionMenu.wordsOnly(
            child: VerseListView(
              verses: pericope.verses,
              fontSize: readingFontSize(context),
              fontFamily: script == TextScript.church
                  ? churchReadingFont(context)
                  : 'OldStandard',
              script: script,
            ),
          )
        else
          const ReadingText(
            'Текст для этого языка Библии ещё не размечен.',
            italic: true,
          ),
        for (final (index, part) in targets.indexed)
          TextButton(
            onPressed: () => _openPassage(context, part),
            child: Text(
              targets.length == 1
                  ? 'Читать целиком →'
                  : 'Отрывок ${index + 1} · ${part.ranges.map((range) => range.label).join(', ')} →',
            ),
          ),
      ],
    );
  }
}
