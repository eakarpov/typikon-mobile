import '../dto/note_quota.dart';
import 'dart:convert';
import 'dart:math';
import '../components/note_submission_status.dart';
import '../dto/priest.dart';
import 'package:flutter/material.dart';

import '../apiMapper/pomyannik.dart';
import '../apiMapper/session.dart';
import '../components/api_error_view.dart';
import '../components/note_sheet.dart';
import '../components/sign_in_needed.dart';
import '../dto/pomyannik.dart';
import '../utils/pomyannik_labels.dart';

/// СБОРКА ЗАПИСКИ.
///
/// **Вид поминовения выбирается первым, и он же решает, кого можно вписать.**
/// Панихида о живых не служится, молебен об усопших — тоже. Показывать все имена
/// подряд и ловить ошибку потом значило бы переложить на человека работу, какую
/// у свечного ящика делает свечница.
///
/// **Предпросмотр считает сервер.** Церковнославянский родительный падеж стоит
/// на словаре личных имён и склонении по схеме — ни того, ни другого на телефоне
/// нет, и подделать это здесь нечем.
class PomyannikNotePage extends StatefulWidget {
  const PomyannikNotePage(
    BuildContext? context, {
    super.key,
    this.vocabularyLoader = getVocabulary,
    this.personsLoader,
    this.quotaLoader = getNoteQuota,
  });
  final Future<NoteQuota> Function() quotaLoader;
  final Future<Vocabulary> Function() vocabularyLoader;
  final Future<List<Person>> Function()? personsLoader;

  @override
  State<PomyannikNotePage> createState() => _PomyannikNotePageState();
}

class _PomyannikNotePageState extends State<PomyannikNotePage> {
  Vocabulary _vocabulary = const Vocabulary();
  List<Person> _persons = const [];

  final Set<String> _chosen = <String>{};
  NoteKindInfo? _kind;
  bool _cross = true;

  Object? _error;
  bool _loading = true;
  bool _building = false;
  bool _sending = false;
  String? _submissionId, _submissionFingerprint;
  NoteSheet? _sheet;
  NoteQuota? _quota;
  Object? _quotaError;
  String? _refusal;

  @override
  void initState() {
    super.initState();
    _load();
    _loadQuota();
  }

  Future<void> _loadQuota() async {
    try {
      final quota = await widget.quotaLoader();
      if (mounted) {
        setState(() {
          _quota = quota;
          _quotaError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _quotaError = e);
    }
  }

  bool get _overQuota => _quota?.exceeds(_chosen.length) ?? false;

  Widget _quotaView() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_quota case final quota?) ...[
          Text(
            'За неделю подано имён: ${quota.used} из ${quota.namesLimit}. '
            'Осталось: ${quota.remaining}.',
          ),
          Text('Сброс лимита: ${quota.resetLabel}.'),
          if (_overQuota)
            Text(
              'Недельный лимит превышен: с этой запиской получится '
              '${quota.used + _chosen.length} из ${quota.namesLimit} имён. '
              'Уменьшите записку или дождитесь сброса.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ] else if (_quotaError != null) ...[
          const Text(
            'Не удалось загрузить недельный лимит. Перед подачей нужна проверка.',
          ),
          TextButton(
            onPressed: _loadQuota,
            child: const Text('Повторить проверку'),
          ),
        ] else
          const Text('Проверяем недельный лимит…'),
      ],
    ),
  );

  List<NoteKindInfo> get _availableKinds => _vocabulary.noteKinds
      .where((kind) => priestServiceLabels.containsKey(kind.key))
      .toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final vocabulary = await widget.vocabularyLoader();
      // Оба разворота сразу: вид поминовения ещё не выбран, и прятать половину
      // помянника до выбора незачем.
      final List<Person> persons;
      if (widget.personsLoader != null) {
        persons = await widget.personsLoader!();
      } else {
        final alive = await getPersons(kind: living, offset: 0);
        final reposed = await getPersons(kind: departed, offset: 0);
        persons = [...alive.items, ...reposed.items];
      }
      if (!mounted) return;

      setState(() {
        _vocabulary = vocabulary;
        _persons = persons;
        final kinds = _availableKinds;
        if (_kind == null || !kinds.any((kind) => kind.key == _kind!.key)) {
          _kind = kinds.firstOrNull;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// Кого можно вписать в этот вид поминовения. Прочие не прячутся, а
  /// показываются недоступными: пропавшее из списка имя читается как «его нет в
  /// помяннике», а оно там есть.
  bool _suits(Person person) => _kind?.accepts(person.kind) ?? true;

  Future<void> _preview() async {
    final kind = _kind;
    if (kind == null || _chosen.isEmpty) return;

    setState(() {
      _building = true;
      _refusal = null;
    });

    try {
      final sheet = await getNoteSheet(kind.key, _chosen.toList());
      if (mounted) setState(() => _sheet = sheet);
    } on SessionExpiredException {
      if (mounted) setState(() => _error = const SessionExpiredException());
    } catch (e) {
      // Отказ проверки — это ответ сервера словами: «панихида — заупокойное
      // поминовение, живых в него не вписывают: Николай». Его и показываем, а не
      // своё «не удалось».
      if (mounted) {
        setState(
          () => _refusal = failureMessage(e, "записку собрать не вышло"),
        );
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Записка",
          style: TextStyle(fontFamily: "OldStandard"),
        ),
        actions: [
          if (_sheet != null)
            IconButton(
              // Значок показывает СОСТОЯНИЕ, а не действие: крест на листе стоит
              // или не стоит. Прежде здесь было наоборот — «плюс», когда крест
              // уже надписан, — и читалось как «добавить ещё».
              tooltip: _cross ? "Печатать без креста" : "Надписать крестом",
              icon: Icon(
                _cross
                    ? Icons.check_box_outlined
                    : Icons.check_box_outline_blank,
              ),
              onPressed: () => setState(() => _cross = !_cross),
            ),
        ],
      ),
      body: Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: _body(),
      ),
      floatingActionButton: _sheet == null && _chosen.isNotEmpty && !_building
          ? FloatingActionButton.extended(
              onPressed: _preview,
              icon: const Icon(Icons.article_outlined),
              label: const Text("Собрать"),
            )
          : null,
    );
  }

  Widget _body() {
    if (_error is SessionExpiredException) {
      return const SignInNeeded(
        message:
            "Записка собирается из вашего помянника — для этого нужен вход.",
      );
    }
    if (_error != null) {
      return ApiErrorView(
        error: _error,
        message: "Не удалось открыть помянник.",
        onRetry: _load,
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());

    final sheet = _sheet;
    if (sheet != null) return _sheetView(sheet);

    return _chooser();
  }

  Widget _sheetView(NoteSheet sheet) {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        _quotaView(),
        NoteSheetView(sheet: sheet, vocabulary: _vocabulary, cross: _cross),
        NoteSheetCaveats(sheet: sheet, vocabulary: _vocabulary),
        if (sheet.span != null)
          Padding(
            padding: const EdgeInsets.only(top: 12.0),
            child: Text(
              "Поминовение с ${humanDate(sheet.span!.from)} по ${humanDate(sheet.span!.to)}. "
              "Срок считается со дня подачи, а она ещё не случилась — на день подачи он сдвинется.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 24.0),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _sending
                    ? null
                    : () => setState(() => _sheet = null),
                child: const Text("Изменить"),
              ),
            ),
            const SizedBox(width: 12.0),
            Expanded(
              child: FilledButton(
                onPressed: _sending || _overQuota || _quota == null
                    ? null
                    : _send,
                child: Text(_sending ? "…" : "Подать"),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12.0),
        Text(
          "Разовую записку можно подать в общую очередь или по коду иерея. "
          "Дата появится после назначения службы. Пожертвование добровольное.",
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  /// Подать записку.
  ///
  /// Имена сервер возьмёт из помянника сам, по их идентификаторам, а не из того,
  /// что мы ему пришлём: иначе проверка имён, ради которой всё и затевалось, не
  /// значила бы ничего.
  Future<void> _send() async {
    final kind = _kind;
    if (kind == null || _sending) return;
    // Recheck after a long-open screen or submission from another device.
    setState(() => _sending = true);
    try {
      final quota = await widget.quotaLoader();
      if (!mounted) return;
      setState(() {
        _quota = quota;
        _quotaError = null;
      });
      if (quota.exceeds(_chosen.length)) return;
    } catch (e) {
      if (mounted) {
        setState(() {
          _quota = null;
          _quotaError = e;
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (!mounted) return;

    bool queue = false;
    if (priestServiceLabels.containsKey(kind.key)) {
      final destination = await showModalBottomSheet<bool>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('В общую очередь'),
                subtitle: const Text('На ближайшую доступную службу'),
                onTap: () => Navigator.pop(context, true),
              ),
              ListTile(
                title: const Text('По коду иерея'),
                subtitle: const Text('Подать конкретному священнику'),
                onTap: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      );
      if (destination == null || !mounted) return;
      queue = destination;
    }
    String? code;
    if (!queue) {
      code = await showDialog<String>(
        context: context,
        builder: (context) => const _AskCode(),
      );
      if (code == null || code.trim().isEmpty || !mounted) return;
    }

    final ids = _chosen.toList()..sort();
    final fingerprint = jsonEncode([kind.key, ids, queue, code?.trim()]);
    if (_submissionFingerprint != fingerprint) {
      final random = Random.secure();
      _submissionId = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _submissionFingerprint = fingerprint;
    }
    setState(() {
      _sending = true;
      _refusal = null;
    });

    try {
      final note = await sendNote(
        kind.key,
        _chosen.toList(),
        code: code?.trim(),
        queue: queue,
        requestId: _submissionId,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Записка подана'),
          content: SingleChildScrollView(
            child: NoteSubmissionStatus(note: note),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Готово'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
    } on SessionExpiredException {
      if (mounted) setState(() => _error = const SessionExpiredException());
    } catch (e) {
      // «Приём не найден», «этого поминовения он не принимает», «слишком часто» —
      // всё это ответы сервера словами, и подменять их своими незачем.
      if (!mounted) return;
      final said = failureMessage(e, "записка не подана");
      setState(() => _refusal = said);
      await _loadQuota();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(said)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _chooser() {
    final kinds = _availableKinds;
    final limit = _vocabulary.limits.maxNamesInNote;

    return ListView(
      children: [
        _quotaView(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 0.0),
          child: DropdownButtonFormField<String>(
            initialValue: _kind?.key,
            decoration: const InputDecoration(labelText: "Что совершается"),
            items: kinds
                .map(
                  (kind) => DropdownMenuItem(
                    value: kind.key,
                    child: Text(kind.label),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() {
              _kind = kinds.firstWhere((kind) => kind.key == value);
              // Выбор вида отсеивает уже отмеченных: панихида о живых не
              // служится, и оставить их отмеченными значило бы собрать записку,
              // которую сервер всё равно не примет.
              _chosen.removeWhere((id) {
                final person = _persons.firstWhere((p) => p.id == id);
                return !_kind!.accepts(person.kind);
              });
            }),
          ),
        ),
        if ((_kind?.note ?? "").isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 6.0, 16.0, 0.0),
            child: Text(
              _kind!.note,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (_refusal != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
            child: Text(
              _refusal!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 4.0),
          child: Text(
            "Выбрано ${_chosen.length} из $limit",
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        ..._persons.map((person) {
          final suits = _suits(person);
          final chosen = _chosen.contains(person.id);
          final full = !chosen && _chosen.length >= limit;

          return CheckboxListTile(
            value: chosen,
            enabled: suits && !full,
            title: Text(
              person.commemorated,
              style: const TextStyle(fontFamily: "OldStandard"),
            ),
            subtitle: Text(
              [
                person.isDeparted ? "о упокоении" : "о здравии",
                rankLabel(_vocabulary, person),
                if (!suits) "в этот вид поминовения не вписывают",
              ].where((part) => part.isNotEmpty).join(", "),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            onChanged: (value) => setState(() {
              if (value == true) {
                _chosen.add(person.id);
              } else {
                _chosen.remove(person.id);
              }
            }),
          );
        }),
        const SizedBox(height: 80.0),
      ],
    );
  }
}

/// Код-приглашение священника.
///
/// Не поиск по справочнику: приём открывается по коду, какой священник раздаёт
/// сам, и искать его по храмам негде — право это личное, а не приходское.
class _AskCode extends StatefulWidget {
  const _AskCode();

  @override
  State<_AskCode> createState() => _AskCodeState();
}

class _AskCodeState extends State<_AskCode> {
  final TextEditingController _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        "Кому подать",
        style: TextStyle(fontFamily: "OldStandard"),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _code,
            autofocus: true,
            decoration: const InputDecoration(hintText: "Код-приглашение"),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          const SizedBox(height: 12.0),
          Text(
            "Код даёт сам священник — ссылкой или объявлением на стенде.",
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Отмена"),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _code.text),
          child: const Text("Подать"),
        ),
      ],
    );
  }
}
