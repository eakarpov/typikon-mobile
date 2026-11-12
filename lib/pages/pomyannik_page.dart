import 'dart:convert';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../apiMapper/commemoration.dart';
import '../apiMapper/session.dart';
import '../components/sign_in_needed.dart';
import '../apiMapper/pomyannik.dart';
import '../components/api_error_view.dart';
import '../dto/pomyannik.dart';
import '../store/store.dart' show appStore;
import '../utils/pomyannik_labels.dart';
import 'commemoration_settings_page.dart';

class PomyannikPage extends StatefulWidget {
  const PomyannikPage(
    BuildContext? context, {
    super.key,
    this.bookLoader,
    this.vocabularyLoader,
  });
  final Future<Map<String, dynamic>> Function(bool trash)? bookLoader;
  final Future<Vocabulary> Function()? vocabularyLoader;
  @override
  State<PomyannikPage> createState() => _BookState();
}

class _BookState extends State<PomyannikPage> with WidgetsBindingObserver {
  List<Person>? persons;
  Vocabulary vocabulary = const Vocabulary();
  Map<String, dynamic> settings = {};
  Map<String, String> groupCatalog = {};
  Object? error;
  String kind = living, group = '', query = '', view = 'edit';
  bool trash = false, busy = false;
  String? readingId;
  String? owner;
  final search = TextEditingController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final requestedOwner = appStore?.state.auth.userId;
    final requestedTrash = trash;
    if (owner != requestedOwner) {
      persons = null;
      settings = {};
      groupCatalog = {};
      readingId = null;
      owner = requestedOwner;
    }
    try {
      final results = await Future.wait([
        widget.bookLoader?.call(trash) ??
            personalBookRequest(trash ? 'trash' : 'book'),
        (widget.vocabularyLoader?.call() ?? getVocabulary()).catchError(
          (_) => const Vocabulary(),
        ),
      ]);
      final data = results[0] as Map<String, dynamic>;
      if (!mounted ||
          requestedOwner != appStore?.state.auth.userId ||
          requestedTrash != trash)
        return;
      setState(() {
        persons = (data['items'] as List)
            .map((p) => Person.fromJson(Map<String, dynamic>.from(p)))
            .toList();
        if (data["groups"] is List)
          groupCatalog = {
            for (final g in data["groups"])
              g["id"] as String: g["name"] as String,
          };
        vocabulary = results[1] as Vocabulary;
        error = null;
        if (!trash) {
          settings = Map<String, dynamic>.from(data['settings']);
          final place = settings['readingPlace'];
          if (readingId == null && place is Map) {
            readingId = place['personId'];
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  List<Person> get selected => (persons ?? [])
      .where(
        (p) =>
            (kind == "all" || p.kind == kind) &&
            (group.isEmpty || p.groups.contains(group)) &&
            (query.isEmpty ||
                [p.name, p.churchName, p.signature, p.relation, ...p.groupNames]
                    .whereType<String>()
                    .join(' ')
                    .toLowerCase()
                    .contains(query.toLowerCase())),
      )
      .toList();
  Future<void> action(Future<void> Function() work) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await work();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failureMessage(e, 'Не удалось выполнить действие')),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    var name = await ask('Вписать имя', 'Имя в именительном падеже');
    if (name == null || name.trim().isEmpty) return;
    final check = await getNameCheck(name.trim());
    if (!mounted) return;
    if (check != null && check.hasHint) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Сверка имени'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, name),
              child: Text('Оставить: $name'),
            ),
            for (final suggestion in check.suggestions)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, suggestion.name),
                child: Text('${suggestion.name} — ${suggestion.why}'),
              ),
          ],
        ),
      );
      if (chosen == null) return;
      name = chosen;
    }
    final enteredName = name;
    final actualName = enteredName.trim();
    final duplicates = (persons ?? [])
        .where(
          (p) =>
              (kind == "all" || p.kind == kind) &&
              p.commemorated.toLowerCase() == actualName.toLowerCase(),
        )
        .length;
    if (duplicates > 0 &&
        !await confirm('Похожее имя уже есть ($duplicates). Вписать ещё одно?'))
      return;
    await action(() async {
      await addPersons([
        {'name': actualName, 'kind': kind},
      ]);
      await load();
    });
  }

  Future<String?> ask(String title, String hint) async {
    final c = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Продолжить'),
          ),
        ],
      ),
    );
    c.dispose();
    return value;
  }

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Продолжить'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> open(Person p) async {
    final changed = await Navigator.pushNamed(
      context,
      '/pomyannik',
      arguments: p.id,
    );
    if (changed == true) await load();
  }

  Future<void> signatures(bool on) async {
    await action(() async {
      await personalBookRequest(
        'book',
        method: 'PUT',
        body: {'action': 'signatures', 'value': on},
      );
      if (mounted) setState(() => settings['showSignatures'] = on);
    });
  }

  Future<void> bookmark(Person p) async {
    await action(() async {
      await personalBookRequest(
        'book',
        method: 'PUT',
        body: {
          'action': 'reading',
          'place': {'personId': p.id, 'group': group, 'kind': kind},
        },
      );
      if (mounted) setState(() => readingId = p.id);
    });
  }

  Future<void> move(Person p, int delta) async {
    final section = persons!.where((v) => v.kind == kind).toList();
    final i = section.indexWhere((v) => v.id == p.id);
    if (i + delta < 0 || i + delta >= section.length) return;
    final other = section[i + delta];
    final ids = persons!.map((v) => v.id).toList();
    final a = ids.indexOf(p.id), b = ids.indexOf(other.id);
    ids[a] = other.id;
    ids[b] = p.id;
    await action(() async {
      await personalBookRequest(
        'book',
        method: 'PUT',
        body: {'action': 'order', 'ids': ids},
      );
      await load();
    });
  }

  Future<void> backup() async => action(() async {
    final data = await personalBookRequest('backup');
    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/json')],
        fileNameOverrides: ['pomyannik-${today()}.json'],
        subject: 'Резервная копия помянника',
      ),
    );
  });
  Future<void> restore() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Резервная копия', extensions: ['json']),
      ],
    );
    if (file == null) return;
    if (await file.length() > 64 * 1024 * 1024)
      throw const FormatException('Файл больше 64 МБ');
    final data = jsonDecode(await file.readAsString());
    if (!await confirm(
      'Восстановить имена из файла? Существующие записи сохранятся, совпадающие записи повторно не добавятся.',
    ))
      return;
    await action(() async {
      final result = await personalBookRequest(
        'restore',
        method: 'POST',
        body: Map<String, dynamic>.from(data),
      );
      await load();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Восстановлено: ${result['added'] ?? result['restored'] ?? 0}',
            ),
          ),
        );
    });
  }

  String rankText(Person p, bool cs) => p.activeRanks
      .map((key) {
        final f = vocabulary.rank(key)?.formFor(p.sex);
        return cs ? (f?.cs ?? f?.genitive ?? '') : (f?.label ?? '');
      })
      .where((s) => s.isNotEmpty)
      .join(' ');
  Future<void> printBook() async => action(() async {
    final escape = const HtmlEscape();
    final names = selected;
    String html(String s) => escape.convert(s);
    final rows = names
        .map(
          (p) =>
              '<p>${kind == 'all' ? '<small>${p.isDeparted ? 'О упокоении' : 'О здравии'}</small>' : ''}${html(rankText(p, true))} ${html(p.slavonic ?? p.commemorated)}${settings['showSignatures'] != false && p.signature != null ? '<small>${html(p.signature!)}</small>' : ''}</p>',
        )
        .join();
    final font = base64Encode(
      (await rootBundle.load(
        'assets/fonts/MonomakhUnicode.otf',
      )).buffer.asUint8List(),
    );
    final content =
        '<!doctype html><meta charset="utf-8"><style>@font-face{font-family:cs;src:url(data:font/otf;base64,$font)}body{font-family:cs;font-size:22px}small{display:block;font-family:serif;font-size:13px}p{break-inside:avoid}</style><h2>${kind == 'all'
            ? 'Помянник'
            : kind == living
            ? 'О здравии'
            : 'О упокоении'}</h2>$rows';
    await const MethodChannel(
      'su.typikon.typikon/utils',
    ).invokeMethod('printPersonalBook', content);
  });
  Future<void> menu(String item) async {
    if (item == 'trash') {
      setState(() {
        trash = !trash;
        persons = null;
        readingId = null;
        view = 'edit';
        group = '';
        query = '';
        search.clear();
      });
      await load();
    }
    if (item == 'settings') {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CommemorationSettingsPage()),
      );
      await load();
    }
    if (item == 'group') {
      final name = await ask('Создать группу', 'Название группы');
      if (name == null || name.trim().isEmpty) return;
      await action(() async {
        await personalBookRequest(
          'groups',
          method: 'POST',
          body: {'name': name.trim()},
        );
        await load();
      });
    }
    if (item == 'backup') await backup();
    if (item == 'restore') {
      try {
        await restore();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(failureMessage(e, 'Файл не восстановлен'))),
          );
      }
    }
    if (item == 'print') await printBook();
    if (item == 'import') {
      if (kind == 'all') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Для импорта выберите раздел: о здравии или о упокоении.',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      await Navigator.pushNamed(context, '/pomyannik/import', arguments: kind);
      await load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = selected;
    final duplicates = <String, int>{};
    String identity(Person p) =>
        '${p.kind}:${p.commemorated.toLowerCase().replaceAll("ё", "е")}';
    for (final p in persons ?? <Person>[]) {
      final k = identity(p);
      duplicates[k] = (duplicates[k] ?? 0) + 1;
    }
    final groups = <String, String>{'': 'Все группы', ...groupCatalog};
    if (group.isNotEmpty) groups.putIfAbsent(group, () => 'Группа не найдена');
    final foundIndex = names.indexWhere((p) => p.id == readingId);
    final index = foundIndex < 0 ? 0 : foundIndex;
    final current = names.isEmpty ? null : names[index < 0 ? 0 : index];
    return Scaffold(
      appBar: AppBar(
        title: Text(trash ? 'Корзина помянника' : 'Помянник'),
        actions: [
          IconButton(
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Обновить',
          ),
          IconButton(
            icon: const Icon(Icons.event_outlined),
            tooltip: 'Ближайшее',
            onPressed: () =>
                Navigator.pushNamed(context, '/pomyannik/upcoming'),
          ),
          IconButton(
            icon: const Icon(Icons.article_outlined),
            tooltip: 'Записка',
            onPressed: () => Navigator.pushNamed(context, '/pomyannik/zapiska'),
          ),
          PopupMenuButton<String>(
            onSelected: menu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'trash',
                child: Text(trash ? 'Вернуться в помянник' : 'Корзина'),
              ),
              if (!trash) ...const [
                PopupMenuItem(value: 'group', child: Text('Создать группу')),
                PopupMenuItem(
                  value: 'settings',
                  child: Text('Имена при чтении'),
                ),
                PopupMenuItem(value: 'import', child: Text('Импорт имён')),
                PopupMenuItem(
                  value: 'backup',
                  child: Text('Экспорт резервной копии'),
                ),
                PopupMenuItem(
                  value: 'restore',
                  child: Text('Восстановить из файла'),
                ),
                PopupMenuItem(
                  value: 'print',
                  child: Text('Печать выбранного раздела'),
                ),
              ],
            ],
          ),
        ],
      ),
      floatingActionButton: trash || kind == "all"
          ? null
          : FloatingActionButton(
              onPressed: busy ? null : add,
              child: const Icon(Icons.add),
            ),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                failureMessage(error, 'Не удалось обновить помянник'),
              ),
            ),
          if (persons == null)
            Expanded(
              child: error is SessionExpiredException
                  ? const SignInNeeded(
                      message: 'Войдите, чтобы открыть личный помянник.',
                    )
                  : error != null
                  ? Center(
                      child: TextButton(
                        onPressed: load,
                        child: const Text('Повторить'),
                      ),
                    )
                  : const Center(child: CircularProgressIndicator()),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: kind,
                      items: const [
                        DropdownMenuItem(
                          value: living,
                          child: Text('О здравии'),
                        ),
                        DropdownMenuItem(
                          value: departed,
                          child: Text('О упокоении'),
                        ),
                        DropdownMenuItem(
                          value: 'all',
                          child: Text('Все имена'),
                        ),
                      ],
                      onChanged: (v) => setState(() => kind = v!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: group,
                      items: groups.entries
                          .map(
                            (g) => DropdownMenuItem(
                              value: g.key,
                              child: Text(g.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => group = v!),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: search,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                  labelText: 'Поиск по имени, подписи, родству и группам',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            if (!trash)
              Padding(
                padding: const EdgeInsets.all(8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'edit', label: Text('Записи')),
                    ButtonSegment(value: 'cs', label: Text('Просмотр ЦС')),
                    ButtonSegment(value: 'read', label: Text('Чтение')),
                  ],
                  selected: {view},
                  onSelectionChanged: (s) => setState(() {
                    view = s.first;
                    final place = settings['readingPlace'];
                    if (view == 'read' && place is Map) {
                      readingId = place['personId'];
                      group = place['group'] ?? '';
                      kind = ['all', living, departed].contains(place['kind'])
                          ? place['kind']
                          : living;
                      search.clear();
                      query = '';
                    }
                  }),
                ),
              ),
            if (!trash)
              Row(
                children: [
                  Checkbox(
                    value: settings['showSignatures'] != false,
                    onChanged: busy ? null : (v) => signatures(v!),
                  ),
                  const Text('Показывать подписи'),
                ],
              ),
            if (trash)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Удалённые записи не участвуют в молитвах. Их можно восстановить.',
                ),
              ),
            if (view != 'edit' && !trash)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Имена — в родительном падеже. Пометы без подтверждённого ЦС написания даны гражданским письмом.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            Expanded(
              child: view == 'read' && !trash
                  ? current == null
                        ? const Center(child: Text('Нет подходящих имён'))
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${index < 0 ? 1 : index + 1} / ${names.length}',
                              ),
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: personalName(current),
                              ),
                              Wrap(
                                alignment: WrapAlignment.center,
                                children: [
                                  TextButton(
                                    onPressed: busy || index <= 0
                                        ? null
                                        : () => bookmark(names[index - 1]),
                                    child: const Text('Назад'),
                                  ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => bookmark(current),
                                    child: const Text('Запомнить место'),
                                  ),
                                  TextButton(
                                    onPressed: busy || index >= names.length - 1
                                        ? null
                                        : () => bookmark(
                                            names[(index < 0 ? 0 : index) + 1],
                                          ),
                                    child: const Text('Далее'),
                                  ),
                                ],
                              ),
                            ],
                          )
                  : ListView.builder(
                      itemCount: names.length,
                      itemBuilder: (ctx, i) {
                        final p = names[i];
                        return ListTile(
                          title: view == 'cs' && !trash
                              ? personalName(p)
                              : Text(
                                  '${rankText(p, false)} ${p.display}'.trim(),
                                ),
                          subtitle: view == 'edit' || trash
                              ? Text(
                                  [
                                    if (settings['showSignatures'] != false &&
                                        p.signature != null)
                                      p.signature!,
                                    if (p.relation != null) p.relation!,
                                    ...p.groupNames,
                                    if ((duplicates[identity(p)] ?? 0) > 1)
                                      'Есть похожая запись',
                                  ].join(' · '),
                                )
                              : null,
                          onTap: trash ? null : () => open(p),
                          trailing: trash
                              ? TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => action(() async {
                                          await personalBookRequest(
                                            'trash',
                                            method: 'POST',
                                            body: {'id': p.id},
                                          );
                                          await load();
                                        }),
                                  child: const Text('Восстановить'),
                                )
                              : view == 'edit' && group.isEmpty && query.isEmpty
                              ? PopupMenuButton<int>(
                                  onSelected: (d) => move(p, d),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: -1,
                                      child: Text('Выше'),
                                    ),
                                    PopupMenuItem(
                                      value: 1,
                                      child: Text('Ниже'),
                                    ),
                                  ],
                                )
                              : null,
                        );
                      },
                    ),
            ),
            if (!trash)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '${persons!.length} / ${vocabulary.limits.maxPersons} имён · показано ${names.length}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget personalName(Person p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (kind == 'all')
        Text(
          p.isDeparted ? 'О упокоении' : 'О здравии',
          style: const TextStyle(fontSize: 14),
        ),
      Text(
        '${rankText(p, true)} ${p.slavonic ?? p.commemorated}'.trim(),
        style: TextStyle(
          fontFamily: p.slavonic != null ? 'Monomakh' : 'OldStandard',
          fontSize: 26,
        ),
      ),
      if (settings['showSignatures'] != false && p.signature != null)
        Text(p.signature!, style: const TextStyle(fontSize: 14)),
      if (p.slavonicSource != 'lexicon')
        const Text(
          'Склонение имени не подтверждено словарём',
          style: TextStyle(fontSize: 12),
        ),
    ],
  );
}
