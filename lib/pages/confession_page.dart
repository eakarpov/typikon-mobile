import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../store/confession.dart';

const _privacyText =
    'Заметки и даты хранятся только на этом устройстве. После отметки '
    '«Прочитано» текст заметки удаляется без возможности восстановления.';

class ConfessionPage extends StatefulWidget {
  final ConfessionStore? store;

  const ConfessionPage({super.key, this.store});

  @override
  State<ConfessionPage> createState() => _ConfessionPageState();
}

class _ConfessionPageState extends State<ConfessionPage> {
  late final _store = widget.store ?? ConfessionStore();
  late var _data = _store.load();
  bool _savingDate = false;

  void _reload() {
    final next = _store.load();
    setState(() {
      _data = next;
    });
  }

  Future<void> _openNote([ConfessionNote? note]) async {
    final deleted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _NotePage(store: _store, note: note),
      ),
    );
    if (!mounted) return;
    _reload();
    if (deleted == true) _message(context, 'Заметка удалена');
  }

  Future<void> _openSettings() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _HistoryPage(store: _store)),
    );
    if (mounted) _reload();
  }

  Future<void> _startReading(
    List<ConfessionNote> notes, {
    required bool recordDate,
  }) async {
    final confirmed = await _confirm(
      context,
      title: 'Войти в режим исповеди?',
      body:
          'Все заметки будут удалены, если прочитать их до конца. '
          'Текущая заметка удаляется без возможности восстановления '
          'после нажатия «Продолжить» или «Завершить». '
          'При выходе текущая и оставшиеся заметки сохраняются.',
      action: 'Продолжить',
    );
    if (!mounted || !confirmed) return;
    final dateSaved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _ReadingPage(notes: notes, store: _store, recordDate: recordDate),
      ),
    );
    if (!mounted) return;
    _reload();
    if (dateSaved != null) {
      _message(
        context,
        dateSaved ? 'Дата исповеди сохранена' : 'Все заметки прочитаны',
      );
    }
  }

  Future<void> _finishConfession() async {
    setState(() => _savingDate = true);
    try {
      final saved = await _store.finishConfession();
      if (!mounted) return;
      if (saved) {
        _message(context, 'Дата исповеди сохранена');
      } else {
        _reload();
      }
    } catch (_) {
      if (mounted) {
        _message(context, 'Не удалось сохранить дату. Повторите попытку.');
      }
    } finally {
      if (mounted) setState(() => _savingDate = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Исповедь'),
      actions: [
        FutureBuilder(
          future: _data,
          builder: (context, snapshot) {
            final data = snapshot.data;
            return IconButton(
              tooltip: 'Режим исповеди',
              icon: const Icon(Icons.menu_book_outlined),
              onPressed:
                  snapshot.connectionState == ConnectionState.done &&
                      data != null &&
                      data.notes.isNotEmpty
                  ? () => _startReading(
                      data.notes,
                      recordDate: data.history.enabled,
                    )
                  : null,
            );
          },
        ),
        IconButton(
          tooltip: 'Настройки исповеди',
          onPressed: _openSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    ),
    body: _StorageView(
      future: _data,
      onRetry: _reload,
      builder: (data) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(_privacyText),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: _openNote,
                icon: const Icon(Icons.add),
                label: const Text('Новая заметка'),
              ),
              if (data.history.enabled)
                OutlinedButton(
                  onPressed: _savingDate ? null : _finishConfession,
                  child: const Text('Завершить исповедь'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (data.notes.isEmpty) const Text('Пока нет заметок'),
          for (final note in data.notes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                note.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openNote(note),
            ),
        ],
      ),
    ),
  );
}

class _ReadingPage extends StatefulWidget {
  final List<ConfessionNote> notes;
  final ConfessionStore store;
  final bool recordDate;

  const _ReadingPage({
    required this.notes,
    required this.store,
    required this.recordDate,
  });

  @override
  State<_ReadingPage> createState() => _ReadingPageState();
}

class _ReadingPageState extends State<_ReadingPage> {
  late final _remaining = Queue.of(widget.notes);
  bool _busy = false;

  Future<void> _advance() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_remaining.isNotEmpty) {
        await widget.store.markRead(_remaining.first.id);
        if (!mounted) return;
        setState(() {
          _remaining.removeFirst();
        });
      }
      if (_remaining.isNotEmpty) return;

      final dateSaved =
          widget.recordDate && await widget.store.finishConfession();
      if (mounted) Navigator.pop(context, dateSaved);
    } catch (_) {
      if (mounted) {
        _message(
          context,
          _remaining.isEmpty
              ? 'Не удалось сохранить дату исповеди. Повторите попытку.'
              : 'Не удалось удалить заметку. Повторите попытку.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Режим исповеди'),
        automaticallyImplyLeading: false,
      ),
      body: _remaining.isEmpty
          ? const Center(child: Text('Все заметки прочитаны'))
          : ListView(
              key: ValueKey(_remaining.first.id),
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Заметка ${widget.notes.length - _remaining.length + 1} из ${widget.notes.length}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  _remaining.first.text,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(12),
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: 8,
          overflowSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Выйти'),
            ),
            FilledButton(
              onPressed: _busy ? null : _advance,
              child: Text(_remaining.length > 1 ? 'Продолжить' : 'Завершить'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NotePage extends StatefulWidget {
  final ConfessionStore store;
  final ConfessionNote? note;

  const _NotePage({required this.store, this.note});

  @override
  State<_NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<_NotePage> {
  late var _note = widget.note ?? widget.store.newDraft();
  late bool _editing = widget.note == null;
  final _controller = TextEditingController();
  bool _busy = false;
  bool _confirming = false;

  bool get _dirty => _editing && _controller.text != _note.text;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirmBack() async {
    if (_busy || _confirming) return;
    _confirming = true;
    final discard = await _confirm(
      context,
      title: 'Выйти без сохранения?',
      body: 'Изменения этой заметки будут потеряны.',
      action: 'Выйти',
    );
    _confirming = false;
    if (mounted && discard) Navigator.pop(context);
  }

  Future<void> _save() async {
    final note = _note.withText(_controller.text.trim());
    setState(() => _busy = true);
    try {
      await widget.store.saveNote(note, isNew: widget.note == null);
      if (!mounted) return;
      _controller.clear();
      if (widget.note == null) {
        Navigator.pop(context);
      } else {
        setState(() {
          _note = note;
          _editing = false;
        });
      }
    } catch (_) {
      if (mounted) {
        _message(context, 'Не удалось сохранить заметку. Повторите попытку.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markRead() async {
    final confirmed = await _confirm(
      context,
      title: 'Отметить заметку прочитанной?',
      body: 'Текст будет удалён с устройства без возможности восстановления.',
      action: 'Прочитано и удалить',
    );
    if (!mounted || !confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.store.markRead(_note.id);
      if (!mounted) return;
      setState(() => _note = _note.withText(''));
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        _message(context, 'Не удалось удалить заметку. Повторите попытку.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_busy && !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _dirty) _confirmBack();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.note == null
              ? 'Новая заметка'
              : (_editing ? 'Редактирование заметки' : 'Заметка к исповеди'),
        ),
        actions: [
          if (!_editing)
            IconButton(
              tooltip: 'Редактировать заметку',
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _controller.text = _note.text;
                      _editing = true;
                    }),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_editing) ...[
            TextField(
              controller: _controller,
              enabled: !_busy,
              minLines: 5,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
              decoration: const InputDecoration(
                labelText: 'Текст заметки',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy || _controller.text.trim().isEmpty
                  ? null
                  : _save,
              child: const Text('Сохранить заметку'),
            ),
          ] else ...[
            Text(_note.text, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _markRead,
              child: const Text('Прочитано'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _HistoryPage extends StatefulWidget {
  final ConfessionStore store;
  const _HistoryPage({required this.store});

  @override
  State<_HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<_HistoryPage> {
  late var _history = widget.store.history();
  bool _busy = false;

  Future<void> _toggle(bool enabled, ConfessionHistory history) async {
    if (!enabled && history.dates.isNotEmpty) {
      final confirmed = await _confirm(
        context,
        title: 'Выключить историю дат?',
        body: 'Сохранённые даты исповеди будут удалены с этого устройства.',
        action: 'Выключить и удалить даты',
      );
      if (!mounted || !confirmed) return;
    }
    setState(() => _busy = true);
    try {
      final next = await widget.store.setHistoryEnabled(enabled);
      if (mounted) {
        setState(() {
          _history = Future.value(next);
        });
      }
    } catch (_) {
      if (mounted) {
        _message(context, 'Не удалось изменить настройку. Повторите попытку.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Настройки исповеди')),
      body: _StorageView(
        future: _history,
        onRetry: () {
          final next = widget.store.history();
          setState(() {
            _history = next;
          });
        },
        builder: (history) => ListView(
          children: [
            SwitchListTile(
              title: const Text('Хранить историю дат исповеди'),
              subtitle: const Text(
                'После нажатия «Завершить исповедь» дата сохраняется только на этом устройстве.',
              ),
              value: history.enabled,
              onChanged: _busy ? null : (enabled) => _toggle(enabled, history),
            ),
            if (history.enabled)
              if (history.dates.isEmpty)
                const ListTile(title: Text('Пока нет сохранённых дат'))
              else
                for (final date in history.dates)
                  ListTile(
                    title: Text(
                      DateFormat('dd.MM.yyyy').format(DateTime.parse(date)),
                    ),
                  ),
          ],
        ),
      ),
    ),
  );
}

class _StorageView<T> extends StatelessWidget {
  final Future<T> future;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  const _StorageView({
    required this.future,
    required this.onRetry,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (!state.hasData) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Не удалось открыть хранилище исповеди'),
              TextButton(onPressed: onRetry, child: const Text('Повторить')),
            ],
          ),
        );
      }
      return builder(state.requireData);
    },
  );
}

void _message(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
