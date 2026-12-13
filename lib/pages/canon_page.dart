import 'package:flutter/material.dart';
import 'package:flutter_redux/flutter_redux.dart';

import '../apiMapper/singing.dart';
import '../components/async_view.dart';
import '../components/pinch_zoom.dart';
import '../components/script_toggle.dart';
import '../components/selection_menu.dart';
import '../components/table_of_contents.dart';
import '../dto/corpus.dart';
import '../store/models/models.dart';
import '../utils/chant_style.dart';
import '../utils/reading_style.dart';
import '../utils/script_convert.dart';
import '../utils/singing_labels.dart';

/// Канон целиком: песни подряд, как в книге — ирмос, затем тропари.
///
/// **Номера песней не сплошные, и это не изъян разбора.** Второй песни нет ни у
/// кого, кроме Великого канона, а трипеснцы Триоди несут три и меньше. Номер
/// показывается тот, что стоит у песни в книге: «Песнь 3» после «Песни 1» — как
/// напечатано.
///
/// Оглавление песней — тем же готовым видом, каким листают день: у канона их
/// девять, и пролистывать их прокруткой на телефоне долго.
class CanonPage extends StatefulWidget {
  const CanonPage(context, {super.key, required this.id});

  final String id;

  @override
  State<CanonPage> createState() => _CanonPageState();
}

class _CanonPageState extends State<CanonPage> {
  late Future<CanonDetail> canon;
  final Map<int, GlobalKey> _odeKeys = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// То же обновление, но жестом. Ждём ответа: иначе кольцо пропадёт раньше.
  Future<void> _refresh() {
    setState(_load);
    return settle(canon);
  }

  void _load() {
    canon = getCanon(widget.id);
  }

  GlobalKey _keyFor(int ode) => _odeKeys.putIfAbsent(ode, () => GlobalKey());

  @override
  Widget build(BuildContext context) {
    final fontSize = StoreProvider.of<AppState>(
      context,
    ).state.settings.fontSize.toDouble();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Канон", style: TextStyle(fontFamily: "OldStandard")),
        actions: [
          FutureBuilder<CanonDetail>(
            future: canon,
            builder: (context, future) => ScriptToggle(
              source: future.hasData
                  ? chantScript(future.data!.canon.language)
                  : TextScript.other,
              onChanged: () => setState(() {}),
            ),
          ),
          FutureBuilder<CanonDetail>(
            future: canon,
            builder: (context, future) {
              final odes = future.data?.odes ?? const <CanonOde>[];
              if (odes.length < 2) return const SizedBox.shrink();

              return IconButton(
                tooltip: "Песни",
                icon: const Icon(Icons.list),
                onPressed: () => showTableOfContents(
                  context,
                  odes
                      .map(
                        (ode) => TocEntry(
                          title: "Песнь ${ode.ode}",
                          anchorKey: _keyFor(ode.ode),
                        ),
                      )
                      .toList(),
                ),
              );
            },
          ),
        ],
      ),
      body: PinchZoom(
        child: Container(
          color: readingBackgroundColor(context),
          child: AsyncView<CanonDetail>(
            future: canon,
            message: "Не удалось открыть канон.",
            onRetry: () => setState(_load),
            onRefresh: _refresh,
            builder: (context, data) => _body(context, data, fontSize),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, CanonDetail detail, double fontSize) {
    final canon = detail.canon;
    final script = chantScript(canon.language);
    final font = readerFont(context, chantFontFamily(canon.language), script);
    final small = Theme.of(context).textTheme.bodySmall;

    final address = <String>[
      bookLabel(canon.book),
      memoryAddress(
        book: canon.book,
        month: canon.month,
        day: canon.day,
        paschaOffset: canon.paschaOffset,
        weekday: canon.weekday,
        memoryTone: canon.memoryTone,
      ),
      serviceLabel(canon.service),
      if (canon.tone != null) "глас ${canon.tone}",
      canonRoleLabel(canon.role),
      languageLabel(canon.language),
    ].where((part) => part.isNotEmpty).join(" · ");

    // Не ListView: тот строит детей лениво, и у раздела за экраном нет
    // контекста — оглавление по нему молча не прокручивало (см. days_page).
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 40.0),
      child: SelectionMenu.wordsOnly(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              canon.memory.isEmpty ? "Без метки памяти" : canon.memory,
              style: TextStyle(
                fontFamily: "OldStandard",
                fontSize: fontSize + 2.0,
              ),
            ),
            if (address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(address, style: small),
              ),
            // Лицо и надписание — разные вещи, и стоят порознь. Сверху то, с чем
            // надписание отождествлено; ниже — как эту же строку напечатала книга,
            // потому что напечатанное и есть свидетельство, а отождествление —
            // вывод из него, и он может быть неверен.
            if (canon.authorLabel.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text("Творение: ${canon.authorLabel}", style: small),
              ),
            if ((canon.creator ?? "").isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2.0),
                child: Text(
                  "Надписание книги: ${canon.creator}",
                  style: small?.copyWith(fontFamily: "OldStandard"),
                ),
              ),
            if ((canon.acrostic ?? "").isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2.0),
                child: Text(
                  "Краегранесие: ${canon.acrostic}",
                  style: small?.copyWith(fontFamily: "OldStandard"),
                ),
              ),
            if (detail.odes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24.0),
                child: Text("Песней этого канона в корпусе нет.", style: small),
              ),
            ...detail.odes.map(
              (ode) => _Ode(
                ode: ode,
                anchorKey: _keyFor(ode.ode),
                fontSize: fontSize,
                font: font,
                script: script,
              ),
            ),
            ScriptCaveat(source: script),
          ],
        ),
      ),
    );
  }
}

class _Ode extends StatelessWidget {
  const _Ode({
    required this.ode,
    required this.anchorKey,
    required this.fontSize,
    required this.font,
    required this.script,
  });

  final CanonOde ode;
  final GlobalKey anchorKey;
  final double fontSize;
  final String font;
  final TextScript script;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 24.0, bottom: 8.0),
          child: Text(
            // Номер книги, а не порядковый: пропуск здесь напечатан, а не наш.
            "Песнь ${ode.ode}",
            style: TextStyle(
              fontFamily: "OldStandard",
              fontWeight: FontWeight.bold,
              fontSize: fontSize + 1.0,
              color: readingRubricColor(context),
            ),
          ),
        ),
        if (ode.irmos.isNotEmpty)
          _Group(
            title: "Ирмос",
            lines: ode.irmos,
            fontSize: fontSize,
            font: font,
            script: script,
          ),
        if (ode.troparia.isNotEmpty)
          _Group(
            title: "Тропари",
            lines: ode.troparia,
            fontSize: fontSize,
            font: font,
            script: script,
          ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.lines,
    required this.fontSize,
    required this.font,
    required this.script,
  });

  final String title;
  final List<CanonLine> lines;
  final double fontSize;
  final String font;
  final TextScript script;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4.0),
        ...lines.map(
          (line) =>
              _Line(line: line, fontSize: fontSize, font: font, script: script),
        ),
        const SizedBox(height: 8.0),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.line,
    required this.fontSize,
    required this.font,
    required this.script,
  });

  final CanonLine line;
  final double fontSize;
  final String font;
  final TextScript script;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;

    final about = <String>[
      markerLabel(line.marker),
      if (line.repeat > 1) "${line.repeat} раза",
      // Текст подставлен из Ирмология: сказать об этом надо, иначе он выдаётся
      // за напечатанный здесь.
      if (line.borrowed) "текст по ссылке",
    ].where((part) => part.isNotEmpty).join(" · ");

    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (about.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 2.0),
              child: Text(
                about,
                style: small?.copyWith(fontStyle: FontStyle.italic),
              ),
            ),
          // Ссылка есть, песнопения по ней нет: греческий слой ссылается на
          // Ирмологий, которого в корпусе нет. Напечатать опознаватель уставным
          // кеглем значило бы выдать машинную строку за ирмос.
          if (line.isUnresolved) ...[
            Text(
              "Текста в корпусе нет: ирмос напечатан ссылкой.",
              style: small,
            ),
            Text(
              line.reference!,
              style: small?.copyWith(fontFamily: "monospace"),
            ),
          ] else
            // Косая черта — перевод строки: так книга размечает строки песнопения.
            ...readerChantLines(context, line.text, script).map(
              (row) => Text(
                row,
                style: TextStyle(
                  fontFamily: font,
                  fontSize: fontSize,
                  height: readingLineHeight(context),
                  color: readingTextColor(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Канон внутри последования — те же строки и песни, без вложенной прокрутки.
class EmbeddedCanon extends StatelessWidget {
  const EmbeddedCanon(this.detail, {super.key});
  final CanonDetail detail;
  @override
  Widget build(BuildContext context) {
    final script = chantScript(detail.canon.language);
    final font = readerFont(
      context,
      chantFontFamily(detail.canon.language),
      script,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final ode in detail.odes)
          _Ode(
            ode: ode,
            anchorKey: GlobalKey(),
            fontSize: readingFontSize(context),
            font: font,
            script: script,
          ),
      ],
    );
  }
}
