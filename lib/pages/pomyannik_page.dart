import '../components/personal_reminder_timing.dart';
import '../utils/commemoration_day.dart';
import '../utils/pomyannik_order.dart';
import 'pomyannik_group_order_page.dart';
import '../fonts/reading_fonts.dart';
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
import '../utils/church_breathing.dart';
import '../utils/pomyannik_suffix.dart';
import '../utils/pomyannik_identity.dart';
import 'commemoration_settings_page.dart';

class PomyannikPage extends StatefulWidget {
  const PomyannikPage(
    BuildContext? context, {
    super.key,
    this.bookLoader,
    this.vocabularyLoader,
    this.readingPlaceSaver,
    this.groupDeleter,
    this.personAdder,
    this.nameChecker,
  });
  final Future<Map<String, dynamic>> Function(bool trash)? bookLoader;
  final Future<Vocabulary> Function()? vocabularyLoader;
  final Future<List<Person>> Function(List<Map<String, dynamic>> persons)?
  personAdder;
  final Future<NameCheck?> Function(String name)? nameChecker;
  final Future<void> Function(Map<String, dynamic> place)? readingPlaceSaver;
  final Future<void> Function(String group, bool deleteNames)? groupDeleter;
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
  final previewScroll = ScrollController();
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
    previewScroll.dispose();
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

  List<Person> get selected => prioritizePomyannik(
    (persons ?? [])
        .where(
          (p) =>
              (kind == "all" || p.kind == kind) &&
              pomyannikGroupMatches(p, group) &&
              (query.isEmpty ||
                  [
                        p.name,
                        p.churchName,
                        p.signature,
                        p.relation,
                        ...p.groupNames,
                      ]
                      .whereType<String>()
                      .join(' ')
                      .toLowerCase()
                      .contains(query.toLowerCase())),
        )
        .toList(),
    groupCatalog.keys.toList(),
  );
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
    final selectedKind = kind;
    final selectedGroup = group;
    var name = await ask('Вписать имя', 'Имя в именительном падеже');
    if (name == null || name.trim().isEmpty) return;
    final check = await (widget.nameChecker ?? getNameCheck)(name.trim());
    if (!mounted) return;
    if (check != null && check.hasHint) {
      final chosen = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Сверка имени'),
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
    final identity = pomyannikIdentity(
      Person(id: '', name: actualName, kind: selectedKind),
    );
    final duplicates = (persons ?? [])
        .where((p) => pomyannikIdentity(p) == identity)
        .length;
    if (duplicates > 0 &&
        !await confirm('Похожее имя уже есть ($duplicates). Вписать ещё одно?'))
      return;
    await action(() async {
      await (widget.personAdder ?? addPersons)([
        {
          'name': actualName,
          'kind': selectedKind,
          if (selectedGroup.isNotEmpty && selectedGroup != ungroupedPomyannik)
            'groups': [selectedGroup],
        },
      ]);
      await load();
    });
  }

  Future<String?> ask(String title, String hint) async {
    var entered = '';
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          onChanged: (value) => entered = value,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, entered),
            child: Text('Продолжить'),
          ),
        ],
      ),
    );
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
              child: Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Продолжить'),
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
      final place = {'personId': p.id, 'group': group, 'kind': kind};
      if (widget.readingPlaceSaver != null) {
        await widget.readingPlaceSaver!(place);
      } else {
        await personalBookRequest(
          'book',
          method: 'PUT',
          body: {'action': 'reading', 'place': place},
        );
      }
      if (mounted) {
        setState(() {
          readingId = p.id;
          settings['readingPlace'] = place;
        });
      }
    });
  }

  Future<void> move(Person p, int delta) async {
    final order = groupCatalog.keys.toList();
    final section = persons!
        .where(
          (v) =>
              v.kind == kind &&
              pomyannikGroupPriority(v, order) ==
                  pomyannikGroupPriority(p, order),
        )
        .toList();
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
              '<p>${kind == 'all' ? '<small>${p.isDeparted ? 'О упокоении' : 'О здравии'}</small>' : ''}${html(rankText(p, true))} ${html(withCommemorationSuffix(p.slavonic == null ? p.commemorated : withInitialBreathing(p.slavonic!), p.commemorationSuffix))}${settings['showSignatures'] != false && p.signature != null ? '<small>${html(p.signature!)}</small>' : ''}</p>',
        )
        .join();
    final font = base64Encode(
      await readingFonts.selectedBytes('church') ??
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
  Future<void> deleteGroup() async {
    if (groupCatalog.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Групп пока нет.')));
      return;
    }
    var selectedGroup = groupCatalog.containsKey(group)
        ? group
        : groupCatalog.keys.first;
    var removeNames = false;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Удалить группу'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                isExpanded: true,
                value: selectedGroup,
                items: [
                  for (final entry in groupCatalog.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (id) {
                  if (id != null) update(() => selectedGroup = id);
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Удалить также все имена этой группы'),
                value: removeNames,
                onChanged: (value) => update(() => removeNames = value == true),
              ),
              Text(
                removeNames
                    ? 'В корзину попадут ${(persons ?? []).where((p) => p.groups.contains(selectedGroup)).length} имён, включая состоящие и в других группах. Их можно восстановить.'
                    : 'Имена сохранятся. У них удалится только принадлежность к этой группе.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'id': selectedGroup,
                'deletePersons': removeNames,
              }),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    await action(() async {
      if (widget.groupDeleter != null) {
        await widget.groupDeleter!(result['id'], result['deletePersons']);
      } else {
        await personalBookRequest('groups', method: 'DELETE', body: result);
      }
      await invalidateCommemorationSnapshots(appStore?.state.auth.userId);
      if (group == result['id']) setState(() => group = '');
      await load();
    });
  }

  Future<void> menu(String item) async {
    if (item == 'sent-notes') {
      await Navigator.pushNamed(context, '/pomyannik/sent');
      return;
    }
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
    if (item == 'signatures') {
      await signatures(settings['showSignatures'] == false);
    }
    if (item == 'reminder-timing') {
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const SafeArea(
          child: SingleChildScrollView(child: PersonalReminderTiming()),
        ),
      );
    }
    if (item == 'settings') {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CommemorationSettingsPage()),
      );
      await load();
    }
    if (item == 'delete-group') await deleteGroup();
    if (item == 'group-order') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PomyannikGroupOrderPage(groups: groupCatalog),
        ),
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

  void showView(String next) => setState(() => view = next);

  @override
  Widget build(BuildContext context) {
    final names = selected;
    final duplicates = <String, int>{};
    for (final p in persons ?? <Person>[]) {
      final k = pomyannikIdentity(p);
      duplicates[k] = (duplicates[k] ?? 0) + 1;
    }
    final groups = <String, String>{
      '': 'Все группы',
      ungroupedPomyannik: 'Без группы',
      ...groupCatalog,
    };
    if (group.isNotEmpty) groups.putIfAbsent(group, () => 'Группа не найдена');
    final foundIndex = names.indexWhere((p) => p.id == readingId);
    final index = foundIndex < 0 ? 0 : foundIndex;
    final current = names.isEmpty ? null : names[index < 0 ? 0 : index];
    final focused = view != 'edit' && !trash;
    return PopScope(
      canPop: !focused,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && focused) showView('edit');
      },
      child: Scaffold(
        appBar: AppBar(
          leading: focused
              ? BackButton(onPressed: () => showView('edit'))
              : null,
          actions: focused
              ? [
                  if (view == 'read')
                    IconButton(
                      onPressed: busy || names.isEmpty || index == 0
                          ? null
                          : () => bookmark(names.first),
                      icon: const Icon(Icons.first_page),
                      tooltip: 'С начала',
                    ),
                ]
              : [
                  if (!trash) ...[
                    IconButton(
                      onPressed: busy || persons == null
                          ? null
                          : () => showView('cs'),
                      icon: const Icon(Icons.visibility_outlined),
                      tooltip: 'Просмотр ЦС',
                    ),
                    IconButton(
                      onPressed: busy || persons == null
                          ? null
                          : () => showView('read'),
                      icon: const Icon(Icons.menu_book_outlined),
                      tooltip: 'Чтение',
                    ),
                  ],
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
                    onPressed: () =>
                        Navigator.pushNamed(context, '/pomyannik/zapiska'),
                  ),
                  PopupMenuButton<String>(
                    onSelected: menu,
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'sent-notes',
                        child: Text('Мои поданные записки'),
                      ),
                      PopupMenuItem(
                        value: 'trash',
                        child: Text(trash ? 'Вернуться в помянник' : 'Корзина'),
                      ),
                      if (!trash)
                        PopupMenuItem(
                          value: 'signatures',
                          enabled: !busy && persons != null,
                          child: Text(
                            settings['showSignatures'] != false
                                ? 'Скрыть подписи в ЦС'
                                : 'Показать подписи в ЦС',
                          ),
                        ),
                      if (!trash) ...const [
                        PopupMenuItem(
                          value: 'delete-group',
                          child: Text('Удалить группу'),
                        ),
                        PopupMenuItem(
                          value: 'group-order',
                          child: Text('Порядок групп'),
                        ),
                        PopupMenuItem(
                          value: 'group',
                          child: Text('Создать группу'),
                        ),
                        PopupMenuItem(
                          value: 'reminder-timing',
                          child: Text('Время напоминаний'),
                        ),
                        PopupMenuItem(
                          value: 'settings',
                          child: Text('Имена при чтении'),
                        ),
                        PopupMenuItem(
                          value: 'import',
                          child: Text('Импорт имён'),
                        ),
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
        floatingActionButton: focused || trash || kind == "all"
            ? null
            : FloatingActionButton(
                onPressed: busy ? null : add,
                child: const Icon(Icons.add),
              ),
        bottomNavigationBar: focused && persons != null
            ? SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: view == 'read'
                      ? readingControls(names, index, current)
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton.icon(
                              onPressed: names.isEmpty
                                  ? null
                                  : () => scrollPreview(-1),
                              icon: const Icon(Icons.chevron_left),
                              label: Text('Назад'),
                            ),
                            TextButton.icon(
                              onPressed: names.isEmpty
                                  ? null
                                  : () => scrollPreview(1),
                              icon: const Icon(Icons.chevron_right),
                              label: Text('Вперёд'),
                            ),
                          ],
                        ),
                ),
              )
            : null,
        body: Column(
          children: [
            if (busy && !focused) const LinearProgressIndicator(),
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
                          child: Text('Повторить'),
                        ),
                      )
                    : Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (!focused) ...[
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
              ],
              if (trash)
                Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'Удалённые записи не участвуют в молитвах. Их можно восстановить.',
                  ),
                ),
              Expanded(
                child: view == 'read' && !trash
                    ? current == null
                          ? Center(child: Text('Нет подходящих имён'))
                          : readingNames(names, index, current)
                    : ListView.builder(
                        controller: view == 'cs' ? previewScroll : null,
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
                                      if ((p.signature ?? '').trim().isNotEmpty)
                                        p.signature!,
                                      if (p.relation != null) p.relation!,
                                      ...p.groupNames,
                                      if ((duplicates[pomyannikIdentity(p)] ??
                                              0) >
                                          1)
                                        'Есть похожая запись',
                                    ].join(' · '),
                                  )
                                : null,
                            onTap: trash || focused ? null : () => open(p),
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
                                    child: Text('Восстановить'),
                                  )
                                : view == 'edit' &&
                                      group.isEmpty &&
                                      query.isEmpty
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
              if (!trash && !focused)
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
      ),
    );
  }

  void scrollPreview(int direction) {
    if (!previewScroll.hasClients) return;
    final position = previewScroll.position;
    previewScroll.animateTo(
      (position.pixels + direction * position.viewportDimension).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
    );
  }

  Widget readingControls(List<Person> names, int index, Person? current) =>
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton.icon(
            onPressed: busy || current == null || index <= 0
                ? null
                : () => bookmark(names[index - 1]),
            icon: const Icon(Icons.chevron_left),
            label: Text('Назад'),
          ),
          TextButton(
            onPressed: busy || current == null ? null : () => bookmark(current),
            child: Text('Запомнить место'),
          ),
          TextButton.icon(
            onPressed: busy || current == null || index >= names.length - 1
                ? null
                : () => bookmark(names[index + 1]),
            icon: const Icon(Icons.chevron_right),
            label: Text('Вперёд'),
          ),
        ],
      );

  Widget readingNames(List<Person> names, int index, Person current) {
    Widget slot(
      Person? person, {
      required bool neighbor,
      required Alignment alignment,
    }) => Expanded(
      child: Align(
        alignment: alignment,
        child: SingleChildScrollView(
          key: neighbor ? ValueKey(alignment) : const ValueKey('current'),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: person == null
              ? const SizedBox.shrink()
              : personalName(person, neighbor: neighbor, centered: true),
        ),
      ),
    );
    return Stack(
      children: [
        Column(
          children: [
            slot(
              index > 0 ? names[index - 1] : null,
              neighbor: true,
              alignment: Alignment.bottomCenter,
            ),
            slot(current, neighbor: false, alignment: Alignment.center),
            slot(
              index + 1 < names.length ? names[index + 1] : null,
              neighbor: true,
              alignment: Alignment.topCenter,
            ),
          ],
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text('${index + 1} / ${names.length}'),
          ),
        ),
      ],
    );
  }

  Widget personalName(
    Person p, {
    bool neighbor = false,
    bool centered = false,
  }) => DefaultTextStyle.merge(
    textAlign: centered ? TextAlign.center : TextAlign.start,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        if (kind == 'all')
          Text(
            p.isDeparted ? 'О упокоении' : 'О здравии',
            style: TextStyle(
              fontSize: neighbor ? 12 : 14,
              color: neighbor ? Colors.grey : null,
            ),
          ),
        Text(
          '${rankText(p, true)} ${withCommemorationSuffix(p.slavonic == null ? p.commemorated : withInitialBreathing(p.slavonic!), p.commemorationSuffix)}'
              .trim(),
          style: TextStyle(
            fontFamily: p.slavonic != null || p.commemorationSuffix != null
                ? churchReadingFont(context)
                : 'OldStandard',
            fontSize: neighbor ? 18 : 26,
            color: neighbor ? Colors.grey : null,
          ),
        ),
        if (settings['showSignatures'] != false && p.signature != null)
          Text(
            p.signature!,
            style: TextStyle(
              fontSize: neighbor ? 12 : 14,
              color: neighbor ? Colors.grey : null,
            ),
          ),
        if (!neighbor && !p.hasNameParadigm && p.slavonicSource != 'manual')
          Text(
            'Склонение имени не подтверждено словарём',
            style: TextStyle(fontSize: 12),
          ),
      ],
    ),
  );
}
