import 'dart:async';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../apiMapper/pomyannik.dart' show getVocabulary;
import '../apiMapper/priest.dart';
import '../apiMapper/session.dart';
import '../apiMapper/v2/errors.dart';
import '../components/api_error_view.dart';
import '../components/note_sheet.dart';
import '../components/priest_service_delete.dart';
import '../components/sign_in_needed.dart';
import '../dto/pomyannik.dart';
import '../dto/priest.dart';
import '../store/actions/actions.dart';
import '../store/store.dart';
import '../utils/priest_time.dart';
import 'priest_settings_page.dart';
import 'priest_service_create_page.dart';

class PriestCabinetPage extends StatefulWidget {
  const PriestCabinetPage({
    super.key,
    this.repository = const PriestRepository(),
    this.initialServiceId,
    this.vocabularyLoader = getVocabulary,
  });
  final String? initialServiceId;
  final PriestRepository repository;
  final Future<Vocabulary> Function() vocabularyLoader;
  @override
  State<PriestCabinetPage> createState() => _PriestCabinetPageState();
}

class _PriestCabinetPageState extends State<PriestCabinetPage>
    with WidgetsBindingObserver {
  PriestProfile? _profile;
  List<PriestServiceQueue> _services = [];
  Vocabulary _vocabulary = const Vocabulary();
  Object? _error, _refreshError;
  DateTime? _lastUpdated;
  bool _fetching = false;
  String? _loadedOwner;
  bool _loading = true,
      _busy = false,
      _reading = false,
      _ended = false,
      _extras = false;
  String? _selected;
  bool _vocabularyLoaded = false;
  final _locallyRead = <String>{};
  final _scroll = ScrollController();
  Timer? _refresh;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_busy) _load();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool refreshProfile = false}) async {
    if (_fetching) return;
    _fetching = true;
    final owner = appStore?.state.auth.userId;
    if (_profile != null && _loadedOwner != owner) {
      setState(() {
        _profile = null;
        _lastUpdated = null;
        _services = [];
        _loading = true;
        _selected = null;
        _locallyRead.clear();
      });
    }
    try {
      final profile = _profile != null && !refreshProfile
          ? _profile!
          : await widget.repository.profile();
      if (!mounted || owner != appStore?.state.auth.userId) return;
      appStore?.dispatch(CommemoratorCheckedAction(profile.approved));
      if (!profile.approved) {
        throw const ApiUnauthorizedException(
          'Доступ иерея пока не подтверждён',
        );
      }
      final services = await widget.repository.queue();
      final vocabulary = _vocabularyLoaded
          ? _vocabulary
          : await widget.vocabularyLoader();
      if (!mounted || owner != appStore?.state.auth.userId) return;
      setState(() {
        _selected ??= widget.initialServiceId;
        final active = services
            .where((s) => s.settings.status == 'reading')
            .firstOrNull;
        _reading = active != null;
        if (active != null) {
          _selected = active.settings.id;
          _extras = active.twoStage
              ? active.settings.readingMode == 'extra'
              : active.unread.any((n) => active.extraIds.contains(n.id));
        }
        _vocabularyLoaded = true;
        _profile = profile;
        _loadedOwner = owner;
        _refreshError = null;
        _lastUpdated = DateTime.now();
        _services = services;
        _vocabulary = vocabulary;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted && owner == appStore?.state.auth.userId) {
        setState(() {
          if (_profile == null ||
              e is SessionExpiredException ||
              e is ApiUnauthorizedException) {
            _error = e;
          } else {
            _refreshError = e;
          }
          _loading = false;
        });
      }
    } finally {
      _fetching = false;
    }
  }

  List<PriestServiceQueue> get _scheduled {
    final now = DateTime.now();
    return _services.where((s) => s.settings.status == 'scheduled').toList()
      ..sort(
        (a, b) => (a.settings.startsAt ?? now)
            .difference(now)
            .inMilliseconds
            .abs()
            .compareTo(
              (b.settings.startsAt ?? now).difference(now).inMilliseconds.abs(),
            ),
      );
  }

  PriestServiceQueue? get _service =>
      _services.where((s) => s.settings.status == 'reading').firstOrNull ??
      _scheduled.where((s) => s.settings.id == _selected).firstOrNull ??
      _scheduled.firstOrNull;
  List<Zapiska> _unread(PriestServiceQueue s) => s.unread
      .where(
        (n) =>
            !n.swept &&
            !_locallyRead.contains(n.readingKey) &&
            (!s.twoStage || n.part == s.phase),
      )
      .toList();
  List<Zapiska> _phaseCards(PriestServiceQueue s) => s.notes
      .where(
        (n) =>
            !s.twoStage ||
            (n.part == s.phase &&
                s.extraIds.contains(n.id) ==
                    (_extras && _mainNotes(s).isEmpty)),
      )
      .toList();
  List<Zapiska> _mainNotes(PriestServiceQueue s) =>
      _unread(s).where((n) => !s.extraIds.contains(n.id)).toList();
  List<Zapiska> _currentNotes(PriestServiceQueue s) {
    final main = _mainNotes(s);
    if (main.isNotEmpty) return main;
    return _extras ? _unread(s) : [];
  }

  bool _readingExtra(PriestServiceQueue s, Zapiska note) =>
      _mainNotes(s).isEmpty &&
      _extras &&
      (!s.twoStage || s.settings.readingMode == 'extra') &&
      s.extraIds.contains(note.id);
  void _message(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(failureMessage(e, 'Не удалось обновить очередь')),
        ),
      );
    }
  }

  Future<void> _read(
    Zapiska note, {
    bool finish = false,
    bool nextExtra = false,
    bool advance = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_service?.twoStage == true && note.part != null) {
        await widget.repository.markPartRead(note.id, note.part!);
      } else {
        await widget.repository.markRead(note.id);
      }
      if (!mounted) return;
      setState(() {
        _locallyRead.add(note.readingKey);
        _ended = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (advance && _service != null) {
        await widget.repository.advancePhase(_service!.settings.id!);
      }
      if (finish && _service != null) {
        await widget.repository.finishService(_service!.settings.id!);
      }
      if (nextExtra && _service != null) {
        await widget.repository.takeExtra(_service!.settings.id!);
      }
      await _load();
    } catch (e) {
      _message(e);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continue(PriestServiceQueue s) async {
    setState(() => _busy = true);
    try {
      await widget.repository.takeExtra(s.settings.id!);
      if (!mounted) return;
      setState(() {
        _extras = true;
        _ended = false;
        _reading = true;
      });
      await _load();
    } catch (e) {
      _message(e);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settings() async {
    if (_profile == null) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PriestSettingsPage(
          profile: _profile!,
          repository: widget.repository,
        ),
      ),
    );
    if (changed == true) {
      await _load(refreshProfile: true);
    }
  }

  Future<void> _start(PriestServiceQueue s) async {
    setState(() => _busy = true);
    try {
      await widget.repository.startService(s.settings.id!);
      await _load();
    } catch (e) {
      _message(e);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advance(PriestServiceQueue service) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.advancePhase(service.settings.id!);
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await _load();
    } catch (e) {
      _message(e);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    final service = _service;
    if (service == null || _busy || _mainNotes(service).isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await widget.repository.finishService(service.settings.id!);
      await _load();
    } catch (e) {
      _message(e);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(PriestServiceSettings service) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (await confirmPriestServiceDeletion(
        context,
        widget.repository,
        service,
      )) {
        await _load();
      }
    } catch (e) {
      _message(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create({PriestServiceSettings? service}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PriestServiceCreatePage(
          repository: widget.repository,
          profile: _profile,
          service: service,
        ),
      ),
    );
    if (changed == true) await _load(refreshProfile: true);
  }

  Future<void> _showServices(bool archive) async {
    List<PriestServiceQueue> services;
    try {
      services = archive
          ? (await widget.repository.archive()).reversed.toList()
          : _scheduled;
    } catch (e) {
      _message(e);
      return;
    }
    if (!mounted || _reading) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(archive ? 'Архив служб' : 'Список служб')),
          body: services.isEmpty
              ? Center(
                  child: Text(
                    archive ? 'Архив пока пуст' : 'Службы пока не созданы',
                  ),
                )
              : ListView(
                  children: [
                    for (final s in services)
                      ListTile(
                        title: Text(
                          priestServiceLabels[s.settings.kind] ??
                              s.settings.kind,
                        ),
                        subtitle: Text(
                          '${priestDateLabel(s.settings.startsAt, s.settings.timeZone)}\n${archive
                              ? s.settings.status == 'expired'
                                    ? 'Завершена автоматически · '
                                    : 'Завершена · '
                              : ''}${s.notes.map((n) => n.id).toSet().length} записок',
                        ),
                        trailing: !archive && s.settings.canEdit
                            ? IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Редактировать службу',
                                onPressed: () async {
                                  final changed = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PriestServiceCreatePage(
                                        repository: widget.repository,
                                        profile: _profile,
                                        service: s.settings,
                                      ),
                                    ),
                                  );
                                  if (changed == true) {
                                    if (context.mounted) Navigator.pop(context);
                                    await _load(refreshProfile: true);
                                  }
                                },
                              )
                            : null,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: Text(
                                  priestServiceLabels[s.settings.kind] ??
                                      'Служба',
                                ),
                              ),
                              body: _list(s),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Кабинет иерея')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Кабинет иерея')),
        body: _error is SessionExpiredException
            ? const SignInNeeded(
                message: 'Войдите, чтобы открыть кабинет иерея.',
              )
            : _error is ApiUnauthorizedException
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Доступ иерея пока не подтверждён.'),
                    TextButton(
                      onPressed: () =>
                          Navigator.pushNamed(context, '/priest/access'),
                      child: const Text('Открыть заявку'),
                    ),
                  ],
                ),
              )
            : ApiErrorView(
                error: _error,
                message: 'Не удалось открыть очередь',
                onRetry: _load,
              ),
      );
    }
    final service = _service;
    final current = service == null ? <Zapiska>[] : _currentNotes(service);
    final note = current.firstOrNull;
    return PopScope(
      canPop: !_reading,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !_reading,
          title: Text(_reading ? 'Поминовение' : 'Кабинет иерея'),
          actions: _reading
              ? []
              : [
                  PopupMenuButton<String>(
                    tooltip: 'Меню служб',
                    onSelected: (value) {
                      switch (value) {
                        case 'create':
                          _create();
                        case 'edit':
                          final selected = _service;
                          if (selected != null) {
                            _create(service: selected.settings);
                          }
                        case 'delete':
                          final selected = _service;
                          if (selected != null) {
                            _delete(selected.settings);
                          }
                        case 'services':
                          _showServices(false);
                        case 'archive':
                          _showServices(true);
                        case 'settings':
                          _settings();
                        case 'code':
                          Clipboard.setData(
                            ClipboardData(text: _profile!.inviteCode),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Код скопирован')),
                          );
                        case 'legacy':
                          Navigator.pushNamed(context, '/pomyannik/prinyatye');
                      }
                    },
                    itemBuilder: (_) => [
                      if (service?.settings.canEdit == true)
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Редактировать службу'),
                        ),
                      if (service?.settings.canEdit == true &&
                          service?.settings.preparing == true)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Удалить службу'),
                        ),
                      PopupMenuItem(
                        value: 'create',
                        child: Text('Создать службу'),
                      ),
                      PopupMenuItem(
                        value: 'services',
                        child: Text('Список служб'),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        child: Text('Архив служб'),
                      ),
                      const PopupMenuItem(
                        value: 'settings',
                        child: Text('Настройки приёма'),
                      ),
                      if (_profile!.inviteCode.isNotEmpty)
                        const PopupMenuItem(
                          value: 'code',
                          child: Text('Скопировать код для прихожан'),
                        ),
                      const PopupMenuItem(
                        value: 'legacy',
                        child: Text('Все принятые записки'),
                      ),
                    ],
                  ),
                ],
        ),
        body: Column(
          children: [
            if (_refreshError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Не удалось обновить очередь. Проверьте подключение.',
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _load,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            if (!_reading)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _profile!.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (_profile!.place.isNotEmpty) Text(_profile!.place),
                    if (_lastUpdated != null)
                      Text(
                        'Обновлено: ${DateFormat('dd.MM, HH:mm').format(_lastUpdated!)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (service != null) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey(service.settings.id),
                        initialValue: service.settings.id,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Служба'),
                        items: [
                          for (final s in _scheduled)
                            DropdownMenuItem(
                              value: s.settings.id,
                              child: Text(
                                '${priestServiceLabels[s.settings.kind]} · ${priestDateLabel(s.settings.startsAt, s.settings.timeZone)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                _selected = v;
                                _extras = false;
                              }),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${service.notes.map((n) => n.id).toSet().length} записок · ${service.settings.acceptedNames} имён · лимит ${service.settings.namesLimit}',
                      ),
                      if (!service.settings.enabled)
                        TextButton(
                          onPressed: _busy ? null : _settings,
                          child: const Text(
                            'Приём записок выключен · настроить',
                          ),
                        ),
                      if (service.settings.preparing) ...[
                        const SizedBox(height: 8),
                        Text(
                          service.settings.canEdit
                              ? 'Через пару минут начнётся подбор записок. Пока службу можно отредактировать.'
                              : 'Через пару минут начнётся подбор записок.',
                        ),
                        if (service.settings.canEdit)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _create(service: service.settings),
                            child: const Text('Редактировать службу'),
                          ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy || service.settings.preparing
                            ? null
                            : () => _start(service),
                        icon: const Icon(Icons.menu_book_outlined),
                        label: const Text('Начать поминовение'),
                      ),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: !_reading
                  ? RefreshIndicator(
                      onRefresh: () => _load(refreshProfile: true),
                      child: service == null
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(24),
                              children: [
                                const Text(
                                  'Службы пока не созданы.',
                                  textAlign: TextAlign.center,
                                ),
                                TextButton(
                                  onPressed: _create,
                                  child: const Text('Создать службу'),
                                ),
                              ],
                            )
                          : _list(service),
                    )
                  : service == null
                  ? const SizedBox.shrink()
                  : note == null || _ended
                  ? _complete(service)
                  : SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (service.twoStage) _phaseHeading(service),
                          Text(
                            'Записка ${_phaseCards(service).indexWhere((n) => n.readingKey == note.readingKey) + 1} из ${_phaseCards(service).length} · ${note.namesCount} имён',
                          ),
                          if (_readingExtra(service, note))
                            const Text('Дополнительное поминовение'),
                          const SizedBox(height: 20),
                          _sheet(note, large: true),
                        ],
                      ),
                    ),
            ),
            if (_reading && service != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (note != null && !_ended) ...[
                        FilledButton(
                          onPressed: _busy
                              ? null
                              : () => _read(
                                  note,
                                  nextExtra: _readingExtra(service, note),
                                ),
                          child: Text(
                            _busy
                                ? 'Сохраняем…'
                                : _readingExtra(service, note)
                                ? 'Помянуть и далее · ещё ${service.phaseWaitingNotes + current.length - 1}'
                                : 'Помянуть',
                          ),
                        ),
                        if (_readingExtra(service, note))
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _read(
                                    note,
                                    finish: !service.hasNextPhase,
                                    advance: service.hasNextPhase,
                                  ),
                            child: Text(
                              service.hasNextPhase
                                  ? 'Помянуть и перейти к усопшим'
                                  : 'Помянуть и закончить',
                            ),
                          ),
                      ],
                      if (!service.hasNextPhase &&
                          _mainNotes(service).isEmpty &&
                          (note == null || _readingExtra(service, note)))
                        TextButton(
                          onPressed: _busy ? null : _finish,
                          child: const Text('Закончить поминовение'),
                        )
                      else if (note == null)
                        TextButton(
                          onPressed: _busy || _unread(service).isNotEmpty
                              ? null
                              : () => _advance(service),
                          child: const Text('Перейти к усопшим'),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(PriestServiceQueue s) {
    if (s.notes.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: const [
          Text('На эту службу записок пока нет.', textAlign: TextAlign.center),
        ],
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        if (s.notes.any((n) => n.part != null)) ...[
          for (final phase in ['living', 'departed'])
            if (s.notes.any((n) => n.part == phase)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(
                  '${phase == 'living' ? 'О здравии' : 'Об упокоении'} · ${s.notes.where((n) => n.part == phase).length} записок · ${s.notes.where((n) => n.part == phase).fold<int>(0, (sum, n) => sum + n.namesCount)} имён',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color:
                        Theme.of(
                              context,
                            ).scaffoldBackgroundColor.computeLuminance() <
                            0.5
                        ? const Color(0xFFFF8A80)
                        : const Color(0xFFB71C1C),
                  ),
                ),
              ),
              for (final note in s.notes.where((n) => n.part == phase))
                _noteCard(s, note),
            ],
        ] else ...[
          for (final note in s.notes) _noteCard(s, note),
        ],
      ],
    );
  }

  Widget _noteCard(PriestServiceQueue s, Zapiska note) => Card(
    child: ListTile(
      leading: Icon(
        note.unread && !_locallyRead.contains(note.readingKey)
            ? Icons.article_outlined
            : Icons.check_circle_outline,
      ),
      title: Text(
        'Записка № ${note.id.length > 8 ? note.id.substring(note.id.length - 8) : note.id} · ${note.namesCount} имён',
      ),
      subtitle: Text(
        '${note.names.any((n) => n.kind == departed) ? 'Об упокоении' : 'О здравии'}'
        '${note.createdAt == null ? '' : ' · подана ${note.createdAt!.toLocal().day}.${note.createdAt!.toLocal().month}'}'
        '\n${note.unread && !_locallyRead.contains(note.readingKey) ? 'Ожидает поминовения' : 'Помянута'}'
        '${s.extraIds.contains(note.id) ? ' · сверх лимита' : ''}',
      ),
      onTap: _busy
          ? null
          : () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (context) => SafeArea(
                child: FractionallySizedBox(
                  heightFactor: .85,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: _sheet(note),
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _phaseHeading(PriestServiceQueue s) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      s.phase == 'living' ? 'О здравии' : 'Об упокоении',
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        color:
            Theme.of(context).scaffoldBackgroundColor.computeLuminance() < 0.5
            ? const Color(0xFFFF8A80)
            : const Color(0xFFB71C1C),
      ),
    ),
  );

  Widget _complete(PriestServiceQueue s) {
    if (s.twoStage) {
      final extra = _unread(s).where((n) => s.extraIds.contains(n.id)).toList();
      final remaining = s.phaseWaitingNotes + extra.length;
      final remainingNames =
          s.phaseWaitingNames +
          extra.fold<int>(0, (sum, n) => sum + n.namesCount);
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _phaseHeading(s),
          Text(
            s.notes.any((n) => n.part == s.phase && n.swept && n.unread)
                ? 'Часть имён недоступна по сроку хранения. Их поминовение не подтверждено.'
                : s.settings.readingMode == 'extra'
                ? 'Дополнительные записки этого этапа помянуты.'
                : 'Полученные записки этого этапа помянуты.',
            textAlign: TextAlign.center,
          ),
          if (remaining > 0) ...[
            const SizedBox(height: 24),
            Text(
              'Можно помянуть ещё $remaining записок · $remainingNames имён.',
            ),
            TextButton(
              onPressed: _busy ? null : () => _continue(s),
              child: const Text('Продолжить поминовение'),
            ),
          ],
        ],
      );
    }
    final preparing =
        s.settings.status == 'scheduled' &&
        s.settings.enabled &&
        (s.settings.readyAt?.isAfter(DateTime.now()) ?? false);
    final missing = _unread(s).isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          preparing
              ? Icons.hourglass_top
              : missing
              ? Icons.pause_circle_outline
              : Icons.check_circle_outline,
          size: 48,
        ),
        const SizedBox(height: 16),
        Text(
          preparing
              ? 'Подбираем записки. Это займёт несколько минут.'
              : missing && _ended
              ? 'Поминовение завершено на этом месте.'
              : !_extras && missing
              ? 'Основная пачка помянута. Остались дополнительные записки.'
              : s.notes.isEmpty
              ? 'На эту службу записок пока нет.'
              : s.notes.any((n) => n.swept && n.unread)
              ? 'Срок хранения части имён истёк. Их поминовение не подтверждено.'
              : 'Все записки на эту службу помянуты.',
          textAlign: TextAlign.center,
        ),
        if (!_extras && s.unread.any((n) => s.extraIds.contains(n.id)))
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _extras = true;
                    _reading = true;
                    _ended = false;
                  }),
            child: const Text('Продолжить дополнительное поминовение'),
          ),
        if (!preparing && s.waitingNotes > 0) ...[
          const SizedBox(height: 24),
          Text(
            'В очереди ожидают ещё ${s.waitingNotes} записок · ${s.waitingNames} имён. Можно взять дополнительные записки.',
          ),
          TextButton(
            onPressed: _busy ? null : () => _continue(s),
            child: const Text('Продолжить поминовение'),
          ),
        ],
      ],
    );
  }

  Widget _sheet(Zapiska note, {bool large = false}) {
    if (note.swept) {
      return Text(
        'Имена удалены по сроку хранения. Было имён: ${note.namesCount}.',
      );
    }
    final sheet = NoteSheet(
      kind: NoteKindInfo(
        key: note.kind,
        label: priestServiceLabels[note.kind] ?? note.kind,
        about: 'both',
      ),
      names: note.names,
    );
    return Column(
      children: [
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.textScalerOf(context).scale(1) * (large ? 1.4 : 1),
            ),
          ),
          child: NoteSheetView(
            sheet: sheet,
            vocabulary: _vocabulary,
            cross: false,
            markUndeclined: true,
          ),
        ),
        if (sheet.undeclined.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '* Без склонения',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
